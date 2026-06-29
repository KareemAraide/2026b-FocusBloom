import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";

const FUNCTION_REGION = "me-west1";
const VERTEX_LOCATION = process.env.VERTEX_AI_LOCATION || "global";
const MODEL_NAME = process.env.VERTEX_AI_MODEL || "gemini-2.5-flash";
const MAX_TASKS = 10;
const MAX_INPUT_CHARS = 4000;
const MAX_REQUESTS_PER_HOUR = 20;
const MAX_REQUESTS_PER_DAY = 80;
const MAX_CHAT_MESSAGES = 20;
const CHAT_DECISION_SCHEMA = {
  type: "OBJECT",
  properties: {
    hasEnoughInformation: { type: "BOOLEAN" },
    assistantMessage: { type: "STRING" },
    tasksInput: { type: "STRING" },
    deadlineAnswer: { type: "STRING" },
    overridesAnswer: { type: "STRING" },
    additionalContext: { type: "STRING" },
  },
  required: [
    "hasEnoughInformation",
    "assistantMessage",
    "tasksInput",
    "deadlineAnswer",
    "overridesAnswer",
    "additionalContext",
  ],
  propertyOrdering: [
    "hasEnoughInformation",
    "assistantMessage",
    "tasksInput",
    "deadlineAnswer",
    "overridesAnswer",
    "additionalContext",
  ],
};
const PLAN_SCHEMA = {
  type: "OBJECT",
  properties: {
    planNote: { type: "STRING" },
    tasks: {
      type: "ARRAY",
      minItems: "1",
      maxItems: String(MAX_TASKS),
      items: {
        type: "OBJECT",
        properties: {
          title: { type: "STRING" },
          description: { type: "STRING" },
          workTimeMinutes: { type: "INTEGER", minimum: 5, maximum: 480 },
          categoryName: { type: "STRING" },
          startOffsetMinutes: { type: "INTEGER", minimum: 0 },
          deadlineOffsetMinutes: { type: "INTEGER", minimum: 0, nullable: true },
        },
        required: [
          "title",
          "description",
          "workTimeMinutes",
          "categoryName",
          "startOffsetMinutes",
          "deadlineOffsetMinutes",
        ],
        propertyOrdering: [
          "title",
          "description",
          "workTimeMinutes",
          "categoryName",
          "startOffsetMinutes",
          "deadlineOffsetMinutes",
        ],
      },
    },
  },
  required: ["planNote", "tasks"],
  propertyOrdering: ["planNote", "tasks"],
};
let dbPromise;

export const assessAiPlanChat = onCall(
  {
    region: FUNCTION_REGION,
    timeoutSeconds: 45,
    memory: "512MiB",
    enforceAppCheck: false,
  },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before using Plan with AI.",
      );
    }

    const data = request.data || {};
    const messages = readChatMessages(data.messages);
    if (messages.length === 0) {
      throw new HttpsError(
        "invalid-argument",
        "Send at least one message before planning.",
      );
    }

    const defaultWorkSeconds = clampInt(
      data.defaultWorkSeconds,
      30 * 60,
      5 * 60,
      8 * 60 * 60,
    );
    const defaultBreakSeconds = clampInt(
      data.defaultBreakSeconds,
      10 * 60,
      0,
      2 * 60 * 60,
    );
    await enforceRateLimit(uid, {
      bucket: "aiPlanChat",
      maxRequestsPerHour: 40,
      maxRequestsPerDay: 140,
    });

    const prompt = buildChatAssessmentPrompt({
      messages,
      personalPreference: readText(data.personalPreference, 1200),
      defaultWorkSeconds,
      defaultBreakSeconds,
      categories: readStringList(data.categories, 20),
    });

    try {
      const parsed = await generateJson(prompt, {
        maxOutputTokens: 900,
        responseSchema: CHAT_DECISION_SCHEMA,
      });
      const decision = normalizeChatDecision(parsed, messages, {
        nowEpochMillis: data.nowEpochMillis,
        timeZoneOffsetMinutes: data.timeZoneOffsetMinutes,
      });
      logger.info("Assessed AI plan chat.", {
        uid,
        hasEnoughInformation: decision.hasEnoughInformation,
        model: MODEL_NAME,
        vertexLocation: VERTEX_LOCATION,
      });
      return decision;
    } catch (error) {
      logger.error("AI plan chat assessment failed.", {
        uid,
        errorName: error && error.name ? error.name : "",
        errorCode: error && error.code ? error.code : "",
        errorStatus: error && error.status ? error.status : "",
        errorMessage: error && error.message ? error.message : String(error),
        errorStack: error && error.stack ? error.stack : "",
      });
      if (error instanceof HttpsError) throw error;
      const fallbackDecision = buildFallbackChatDecision(messages, {
        nowEpochMillis: data.nowEpochMillis,
        timeZoneOffsetMinutes: data.timeZoneOffsetMinutes,
      });
      logger.warn("Returned fallback AI chat assessment.", {
        uid,
        hasEnoughInformation: fallbackDecision.hasEnoughInformation,
      });
      return fallbackDecision;
    }
  },
);

export const generateAiPlan = onCall(
  {
    region: FUNCTION_REGION,
    timeoutSeconds: 60,
    memory: "512MiB",
    enforceAppCheck: false,
  },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) {
      throw new HttpsError(
        "unauthenticated",
        "Sign in before generating an AI plan.",
      );
    }

    const data = request.data || {};
    const tasksInput = readText(data.tasksInput, MAX_INPUT_CHARS);
    if (!tasksInput) {
      throw new HttpsError(
        "invalid-argument",
        "Describe at least one task before generating a plan.",
      );
    }

    const defaultWorkSeconds = clampInt(
      data.defaultWorkSeconds,
      30 * 60,
      5 * 60,
      8 * 60 * 60,
    );
    const defaultBreakSeconds = clampInt(
      data.defaultBreakSeconds,
      10 * 60,
      0,
      2 * 60 * 60,
    );
    const nowEpochMillis = clampInt(
      data.nowEpochMillis,
      Date.now(),
      0,
      4102444800000,
    );
    const timeZoneOffsetMinutes = clampInt(
      data.timeZoneOffsetMinutes,
      0,
      -14 * 60,
      14 * 60,
    );
    const categories = readStringList(data.categories, 20);
    await enforceRateLimit(uid, {
      bucket: "aiPlan",
      maxRequestsPerHour: MAX_REQUESTS_PER_HOUR,
      maxRequestsPerDay: MAX_REQUESTS_PER_DAY,
    });

    const prompt = buildPrompt({
      tasksInput,
      deadlineAnswer: readText(data.deadlineAnswer, 1200),
      overridesAnswer: readText(data.overridesAnswer, 1200),
      additionalContext: readText(data.additionalContext, 1200),
      personalPreference: readText(data.personalPreference, 1200),
      defaultWorkSeconds,
      defaultBreakSeconds,
      categories,
      nowEpochMillis,
      timeZoneOffsetMinutes,
    });

    const project = projectId();
    if (!project) {
      logger.error("Missing Google Cloud project id for Vertex AI call.");
      throw new HttpsError(
        "failed-precondition",
        "AI planning is not configured for this Firebase project.",
      );
    }

    try {
      const parsed = await generateJson(prompt, {
        maxOutputTokens: 3200,
        responseSchema: PLAN_SCHEMA,
      });
      const tasks = normalizeTasks(parsed.tasks, defaultWorkSeconds);
      if (tasks.length === 0) {
        throw new Error("AI returned no usable tasks.");
      }
      const scheduledTasks = adjustPlanSchedule(tasks, {
        text: [
          tasksInput,
          readText(data.deadlineAnswer, 1200),
          readText(data.overridesAnswer, 1200),
          readText(data.additionalContext, 1200),
        ].join("\n"),
        defaultWorkSeconds,
        defaultBreakSeconds,
        nowEpochMillis,
        timeZoneOffsetMinutes,
        categories,
      });
      logger.info("Generated AI plan draft.", {
        uid,
        taskCount: scheduledTasks.length,
        model: MODEL_NAME,
        vertexLocation: VERTEX_LOCATION,
      });
      return {
        planNote: buildPlanNote({
          text: [
            tasksInput,
            readText(data.deadlineAnswer, 1200),
            readText(data.overridesAnswer, 1200),
            readText(data.additionalContext, 1200),
          ].join("\n"),
          taskCount: scheduledTasks.length,
        }),
        tasks: scheduledTasks,
      };
    } catch (error) {
      logger.error("AI plan generation failed.", {
        uid,
        errorName: error && error.name ? error.name : "",
        errorCode: error && error.code ? error.code : "",
        errorStatus: error && error.status ? error.status : "",
        errorMessage: error && error.message ? error.message : String(error),
        errorStack: error && error.stack ? error.stack : "",
      });
      if (error instanceof HttpsError) throw error;
      const fallbackTasks = buildFallbackTasks({
        tasksInput,
        deadlineAnswer: readText(data.deadlineAnswer, 1200),
        overridesAnswer: readText(data.overridesAnswer, 1200),
        additionalContext: readText(data.additionalContext, 1200),
        defaultWorkSeconds,
        defaultBreakSeconds,
        categories,
        nowEpochMillis,
        timeZoneOffsetMinutes,
      });
      if (fallbackTasks.length > 0) {
        logger.warn("Returned fallback AI plan draft.", {
          uid,
          taskCount: fallbackTasks.length,
        });
        return {
          planNote: buildPlanNote({
            text: [
              tasksInput,
              readText(data.deadlineAnswer, 1200),
              readText(data.overridesAnswer, 1200),
              readText(data.additionalContext, 1200),
            ].join("\n"),
            taskCount: fallbackTasks.length,
          }),
          tasks: fallbackTasks,
        };
      }
      throw new HttpsError("internal", "Could not generate an AI plan right now.");
    }
  },
);

async function enforceRateLimit(
  uid,
  { bucket, maxRequestsPerHour, maxRequestsPerDay },
) {
  const now = Date.now();
  const hourWindowMillis = 60 * 60 * 1000;
  const dayKey = new Date(now).toISOString().slice(0, 10);
  const firestoreDb = await getDb();
  const ref = firestoreDb.doc(`users/${uid}/rateLimits/${bucket}`);

  await firestoreDb.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(ref);
    const current = snapshot.exists ? snapshot.data() : {};
    const windowStartedAtMillis =
      Number.isFinite(current.windowStartedAtMillis) &&
      now - current.windowStartedAtMillis < hourWindowMillis
        ? current.windowStartedAtMillis
        : now;
    const hourlyCount =
      windowStartedAtMillis === current.windowStartedAtMillis
        ? Number.parseInt(current.hourlyCount || 0, 10)
        : 0;
    const dailyCount =
      current.dayKey === dayKey
        ? Number.parseInt(current.dailyCount || 0, 10)
        : 0;

    if (hourlyCount >= maxRequestsPerHour) {
      throw new HttpsError(
        "resource-exhausted",
        "AI planning limit reached. Try again later.",
      );
    }
    if (dailyCount >= maxRequestsPerDay) {
      throw new HttpsError(
        "resource-exhausted",
        "Daily AI planning limit reached. Try again tomorrow.",
      );
    }

    transaction.set(
      ref,
      {
        windowStartedAtMillis,
        hourlyCount: hourlyCount + 1,
        dayKey,
        dailyCount: dailyCount + 1,
        updatedAtMillis: now,
      },
      { merge: true },
    );
  });
}

async function generateJson(prompt, { maxOutputTokens, responseSchema }) {
  const project = projectId();
  if (!project) {
    logger.error("Missing Google Cloud project id for Vertex AI call.");
    throw new HttpsError(
      "failed-precondition",
      "AI planning is not configured for this Firebase project.",
    );
  }

  const { GoogleGenAI } = await import("@google/genai");
  const ai = new GoogleGenAI({
    vertexai: true,
    project,
    location: VERTEX_LOCATION,
  });
  const result = await ai.models.generateContent({
    model: MODEL_NAME,
    contents: prompt,
    config: {
      temperature: 0.25,
      maxOutputTokens,
      responseMimeType: "application/json",
      responseSchema,
    },
  });
  const text = responseText(result);
  try {
    return parseAiJson(text);
  } catch (parseError) {
    logger.warn("AI returned invalid JSON. Retrying once.", {
      errorName: parseError && parseError.name ? parseError.name : "",
      errorMessage:
        parseError && parseError.message ? parseError.message : String(parseError),
      responsePreview: text.slice(0, 500),
    });
    const retryResult = await ai.models.generateContent({
      model: MODEL_NAME,
      contents: buildJsonRepairPrompt(prompt, text),
      config: {
        temperature: 0,
        maxOutputTokens,
        responseMimeType: "application/json",
        responseSchema,
      },
    });
    return parseAiJson(responseText(retryResult));
  }
}

async function getDb() {
  if (!dbPromise) {
    dbPromise = Promise.all([
      import("firebase-admin/app"),
      import("firebase-admin/firestore"),
    ]).then(([app, firestore]) => {
      app.initializeApp();
      return firestore.getFirestore();
    });
  }
  return dbPromise;
}

function buildJsonRepairPrompt(originalPrompt, invalidResponse) {
  return [
    "You previously returned invalid JSON for this request.",
    "Return the same kind of answer again as strict valid JSON only.",
    "Do not include Markdown, comments, trailing commas, or text outside the JSON object.",
    "Use double quotes for all JSON strings and property names.",
    "If a value is unknown, use an empty string or null according to the schema.",
    "",
    "Original request:",
    originalPrompt,
    "",
    "Invalid response to repair:",
    invalidResponse.slice(0, 6000),
  ].join("\n");
}

function buildPrompt({
  tasksInput,
  deadlineAnswer,
  overridesAnswer,
  additionalContext,
  personalPreference,
  defaultWorkSeconds,
  defaultBreakSeconds,
  categories,
  nowEpochMillis,
  timeZoneOffsetMinutes,
}) {
  const defaultWorkMinutes = Math.round(defaultWorkSeconds / 60);
  const defaultBreakMinutes = Math.round(defaultBreakSeconds / 60);
  const categoryLine =
    categories.length > 0 ? categories.join(", ") : "General";

  return [
    "You are FocusBloom's planning assistant.",
    "Create a practical task draft for a productivity app.",
    "Return strict JSON only. Do not include Markdown, comments, or extra text.",
    "",
    "JSON shape:",
    "{",
    '  "planNote": "short explanation of how the draft was scoped",',
    '  "tasks": [',
    "    {",
    '      "title": "short actionable task title",',
    '      "description": "brief helpful context for the user",',
    '      "workTimeMinutes": 25,',
    '      "categoryName": "one category name",',
    '      "startOffsetMinutes": 0,',
    '      "deadlineOffsetMinutes": null',
    "    }",
    "  ]",
    "}",
    "",
    `Rules:`,
    `- Return between 1 and ${MAX_TASKS} tasks.`,
    "- For multi-session studying or exam preparation, prefer up to 10 meaningful tasks when the deadline window allows it.",
    "- Split large goals into useful steps, but do not create filler tasks.",
    `- If the user asked for a large plan and did not ask for fewer tasks, return exactly ${MAX_TASKS} meaningful tasks.`,
    "- Titles must be user-facing and under 80 characters.",
    "- Descriptions must be under 240 characters.",
    "- workTimeMinutes must be between 5 and 480.",
    "- Respect the user's available days, daily hours, continuous study limit, break preferences, and preferred work windows when provided.",
    `- The app can save at most ${MAX_TASKS} AI draft tasks at once. If the user selected a split preference, follow it exactly.`,
    "- If the user selected today, today only, or starting from now, schedule the tasks sequentially for today with the requested breaks.",
    "- If the user selected key milestones, create the most important milestone tasks instead of pretending to cover every possible session.",
    "- planNote must briefly say how the task limit was handled, for example: Drafted 10 tasks for today, Drafted 10 tasks across your available days, or Drafted 10 milestone tasks.",
    "- If the user gave an exact preferred start time, schedule the first suitable task at that exact local time.",
    "- If the user gave study/work days or preferred hours, schedule only inside those windows.",
    "- Use startOffsetMinutes to order the plan from now, including breaks.",
    "- For multi-session studying or exam preparation with a future deadline, spread tasks over the available days instead of placing all tasks on the current day.",
    "- Interpret ambiguous numeric dates such as 11/07 as day/month when the user's locale is likely outside the United States.",
    "- Use deadlineOffsetMinutes only when the user gave a deadline. Otherwise use null.",
    "- Prefer an existing category name when it fits.",
    "- If no existing category fits, infer a specific category from the goal, course, project, or domain.",
    "- Do not use General unless the task is truly generic and no better category can be inferred.",
    `- Existing categories: ${categoryLine}.`,
    `- Default work block: ${defaultWorkMinutes} minutes.`,
    `- Default break between tasks: ${defaultBreakMinutes} minutes.`,
    `- Current device time: ${formatLocalTimestamp(nowEpochMillis, timeZoneOffsetMinutes)}.`,
    `- Device timezone offset minutes: ${timeZoneOffsetMinutes}.`,
    "",
    "User input:",
    `Tasks: ${tasksInput}`,
    `Deadline notes: ${deadlineAnswer || "none"}`,
    `Overrides: ${overridesAnswer || "none"}`,
    `Extra context: ${additionalContext || "none"}`,
    `Saved personal preference: ${personalPreference || "none"}`,
  ].join("\n");
}

function buildChatAssessmentPrompt({
  messages,
  personalPreference,
  defaultWorkSeconds,
  defaultBreakSeconds,
  categories,
}) {
  const defaultWorkMinutes = Math.round(defaultWorkSeconds / 60);
  const defaultBreakMinutes = Math.round(defaultBreakSeconds / 60);
  const categoryLine =
    categories.length > 0 ? categories.join(", ") : "General";
  const conversation = messages
    .map((message) => `${message.role}: ${message.text}`)
    .join("\n");

  return [
    "You are FocusBloom's planning assistant.",
    "Your job is to decide whether you have enough information to create a useful task plan.",
    "Return strict JSON only. Do not include Markdown, comments, or extra text.",
    "",
    "JSON shape:",
    "{",
    '  "hasEnoughInformation": false,',
    '  "assistantMessage": "one short message to show the user",',
    '  "tasksInput": "best extracted task or goal description",',
    '  "deadlineAnswer": "best extracted deadline notes or empty string",',
    '  "overridesAnswer": "best extracted timing/order/preference overrides or empty string",',
    '  "additionalContext": "other useful context or empty string"',
    "}",
    "",
    "Decision rules:",
    "- Ask at most one clear follow-up question when important details are missing.",
    "- If a task has no schedule or deadline details, ask when it should be scheduled and whether it has a deadline. If the user says it is flexible, continue.",
    "- Missing exact durations are acceptable; defaults are available.",
    "- For simple one-off tasks, mark hasEnoughInformation true only when there is at least one clear task/goal and either schedule/deadline details or an explicit flexible/no-deadline answer.",
    "- For exams, studying, courses, homework, projects, or any multi-session plan, do not mark hasEnoughInformation true until the user gives enough scheduling constraints for a realistic calendar plan.",
    "- For exams/studying/courses/homework/projects, collect these details before hasEnoughInformation is true: target date or deadline, or an explicit flexible answer; topics/materials; available study/work days; available hours per day; maximum continuous study/work duration; preferred break duration or break frequency; and preferred study/work hours.",
    "- If a preferred category would help, ask for it as optional in the same follow-up question, but do not block planning only because the user did not name a category.",
    "- If several scheduling details are missing, ask one compact question that requests the missing details together.",
    "- Treat short answers as replies to your previous question. If you asked how many hours per day and the user says '10 hours', that means 10 hours per day.",
    "- A preferred start time is enough for preferred study/work hours; do not require both a start and end time.",
    "- Do not repeat a question that the user already answered in earlier messages.",
    `- You can draft at most ${MAX_TASKS} tasks. If the user's deadline and availability imply more sessions than that, ask how to use the ${MAX_TASKS} draft tasks before generating. Example: today only, spread across the available days, or key milestones.`,
    "- If the user says they do not know a scheduling detail, treat it as flexible and continue.",
    "- When hasEnoughInformation is true, assistantMessage must say you have enough information and ask if they want to add more before making the plan.",
    "- When hasEnoughInformation is false, assistantMessage must be the next helpful follow-up question.",
    "- Do not ask the user to confirm a plan inside assistantMessage. The app will show the confirmation popup.",
    "",
    `Default work block: ${defaultWorkMinutes} minutes.`,
    `Default break between tasks: ${defaultBreakMinutes} minutes.`,
    `Existing categories: ${categoryLine}.`,
    `Saved personal preference: ${personalPreference || "none"}.`,
    "",
    "Conversation:",
    conversation,
  ].join("\n");
}

function normalizeChatDecision(
  parsed,
  messages,
  {nowEpochMillis = Date.now(), timeZoneOffsetMinutes = 0} = {},
) {
  const userText = messages
    .filter((message) => message.role === "user")
    .map((message) => message.text)
    .join("\n");
  const lastUserText = [...messages]
    .reverse()
    .find((message) => message.role === "user")?.text || "";
  const parsedTasksInput = readText(
    parsed && parsed.tasksInput,
    MAX_INPUT_CHARS,
  );
  const fallbackTasksInput = isSplitPreferenceOnly(lastUserText) ?
    "" :
    lastUserText;
  const rawTasksInput = parsedTasksInput || fallbackTasksInput;
  const tasksInput = isSplitPreferenceOnly(rawTasksInput) ? "" : rawTasksInput;
  const forcedFollowUp = requiredSchedulingFollowUpFromMessages(messages, {
    nowEpochMillis,
    timeZoneOffsetMinutes,
  });
  const hasEnoughInformation = tasksInput.length > 0 && !forcedFollowUp;
  const fallbackMessage = hasEnoughInformation
    ? "I have enough information to make a draft plan. Do you want to add anything else first?"
    : forcedFollowUp || "What are the task(s) you want to plan?";

  return {
    hasEnoughInformation,
    assistantMessage: forcedFollowUp ||
      readText(parsed && parsed.assistantMessage, 300) ||
      fallbackMessage,
    tasksInput,
    deadlineAnswer: readText(parsed && parsed.deadlineAnswer, 1200),
    overridesAnswer: readText(parsed && parsed.overridesAnswer, 1200),
    additionalContext: readText(parsed && parsed.additionalContext, 1200),
  };
}

function buildFallbackChatDecision(
  messages,
  {nowEpochMillis = Date.now(), timeZoneOffsetMinutes = 0} = {},
) {
  const userText = messages
    .filter((message) => message.role === "user")
    .map((message) => message.text)
    .join("\n");
  const tasksInput = extractFallbackTaskInput(userText);
  const forcedFollowUp = requiredSchedulingFollowUpFromMessages(messages, {
    nowEpochMillis,
    timeZoneOffsetMinutes,
  });
  const hasEnoughInformation = tasksInput.length > 0 && !forcedFollowUp;

  return {
    hasEnoughInformation,
    assistantMessage: hasEnoughInformation
      ? "I have enough information to make a draft plan."
      : forcedFollowUp || "What are the task(s) you want to plan?",
    tasksInput,
    deadlineAnswer: extractDateNotes(userText),
    overridesAnswer: userText,
    additionalContext: userText,
  };
}

function extractFallbackTaskInput(userText) {
  const lines = readText(userText, MAX_INPUT_CHARS)
    .split(/\n+/)
    .map((line) => line.trim())
    .filter(Boolean);
  if (lines.length === 0) return "";
  const meaningfulLines = lines.filter((line) => !isSplitPreferenceOnly(line));
  if (meaningfulLines.length === 0) return "";
  const combined = meaningfulLines.join("\n");
  if (isSplitPreferenceOnly(combined)) return "";
  const lower = combined.toLowerCase();
  const subjectMatch =
    lower.match(/\btheory of computation\b/) ||
    lower.match(/\b(?:exam|test|quiz|course)\s+(?:in|for|about)\s+([a-z0-9 &-]{3,80})\b/) ||
    lower.match(/\b([a-z0-9 &-]{3,80})\s+(?:exam|test|quiz|course)\b/);
  if (subjectMatch) {
    const subject = subjectMatch[1] || subjectMatch[0];
    return `Study ${titleCase(subject)} for exam`;
  }
  return combined;
}

function isSplitPreferenceOnly(text) {
  const normalized = readText(text, MAX_INPUT_CHARS).toLowerCase();
  if (!normalized) return false;

  const hasSplitPreference =
    /\b(today|tomorrow|tonight|this week|today only|all today|focus on today|starting now|starting from now|from now|spread|across (?:my )?(?:available )?days|key milestones|milestones|first 10|first ten|next 10|next ten|split|use the 10 tasks)\b/.test(normalized);
  if (!hasSplitPreference) return false;

  const hasConcreteGoal =
    /\b(exam|test|quiz|course|study|homework|assignment|project|presentation|paper|report|laundry|shopping|flight|bags|clean|email|meeting|call|buy|prepare|review|practice|solve|write|read|task|tasks|plan)\b/.test(normalized);
  return !hasConcreteGoal;
}

function extractDateNotes(text) {
  const match = text.match(/\b(\d{1,2})[./-](\d{1,2})(?:[./-](\d{2,4}))?\b/);
  return match ? `Deadline or exam date: ${match[0]}` : "";
}

function requiredSchedulingFollowUp(text) {
  return schedulingFollowUpFromSlots(
    extractPlanningSlots([{role: "user", text: readText(text, MAX_INPUT_CHARS)}]),
  );
}

function requiredSchedulingFollowUpFromMessages(
  messages,
  {nowEpochMillis = Date.now(), timeZoneOffsetMinutes = 0} = {},
) {
  return schedulingFollowUpFromSlots(
    extractPlanningSlots(messages, {nowEpochMillis, timeZoneOffsetMinutes}),
  );
}

function schedulingFollowUpFromSlots(slots) {
  if (!slots.isMultiSessionPlan) {
    if (!slots.hasScheduleOrDeadline && !slots.hasFlexibleSchedule) {
      return "When should I schedule it, and does it have a deadline? If it is flexible, say flexible.";
    }
    return "";
  }

  const missing = [];
  if (!slots.hasScheduleOrDeadline && !slots.hasFlexibleSchedule) {
    missing.push("the target date or deadline, or say it is flexible");
  }
  if (!slots.hasTopicDetails) missing.push("the topics or materials");
  if (!slots.hasAvailabilityDays) missing.push("which days you can work");
  if (!slots.hasDailyHours) missing.push("how many hours per day");
  if (!slots.hasContinuousStudyLimit) {
    missing.push("how long you can work continuously");
  }
  if (!slots.hasBreakPreference) {
    missing.push("your preferred break length or break frequency");
  }
  if (!slots.hasPreferredWorkWindow) {
    missing.push("your preferred work hours");
  }
  if (missing.length === 0 && slots.exceedsMaxDraftTasks && !slots.hasTaskLimitSplitPreference) {
    return `I can draft up to ${MAX_TASKS} tasks. Your availability could create more sessions than that before the deadline. How should I use the ${MAX_TASKS} tasks: focus on today, spread them across the available days, or make them key milestones?`;
  }
  if (missing.length === 0) return "";

  if (missing.length === 1 && missing[0] === "which days you can work") {
    return "Which days can you study or work? You can answer every day, weekdays, weekends, today, or specific days.";
  }

  return [
    "Before I make the plan, tell me ",
    compactList(missing),
    ".",
  ].join("");
}

function extractPlanningSlots(
  messages,
  {nowEpochMillis = Date.now(), timeZoneOffsetMinutes = 0} = {},
) {
  const slots = {
    isMultiSessionPlan: false,
    hasScheduleOrDeadline: false,
    hasFlexibleSchedule: false,
    hasTopicDetails: false,
    hasAvailabilityDays: false,
    hasDailyHours: false,
    hasContinuousStudyLimit: false,
    hasBreakPreference: false,
    hasPreferredWorkWindow: false,
    hasTaskLimitSplitPreference: false,
    exceedsMaxDraftTasks: false,
    dailyCapacityMinutes: null,
    continuousMinutes: null,
    deadlineOffsetMinutes: null,
    todayOnly: false,
  };
  let previousAssistant = "";
  const userTexts = [];

  for (const message of messages) {
    const text = readText(message && message.text, MAX_INPUT_CHARS);
    const normalized = text.toLowerCase();
    if (!text) continue;

    if (message.role === "assistant") {
      previousAssistant = normalized;
      continue;
    }
    if (message.role !== "user") continue;
    userTexts.push(normalized);

    const metaQuestion = isMetaPlanningQuestion(normalized);
    const askedDays = asksForDays(previousAssistant);
    const askedDailyHours = asksForDailyHours(previousAssistant);
    const askedContinuous = asksForContinuousStudy(previousAssistant);
    const askedBreaks = asksForBreaks(previousAssistant);
    const askedPreferredWindow = asksForPreferredWorkWindow(previousAssistant);

    slots.isMultiSessionPlan = slots.isMultiSessionPlan ||
      isMultiSessionPlan(normalized);
    slots.hasTopicDetails = slots.hasTopicDetails || hasTopicDetails(normalized);
    slots.hasAvailabilityDays = slots.hasAvailabilityDays ||
      hasAvailabilityDays(normalized) ||
      (askedDays && hasDayAnswer(normalized));
    slots.hasDailyHours = slots.hasDailyHours ||
      hasDailyHours(normalized) ||
      (askedDailyHours && hasBareHourDuration(normalized));
    slots.hasContinuousStudyLimit = slots.hasContinuousStudyLimit ||
      hasContinuousStudyLimit(normalized) ||
      ((askedContinuous || askedBreaks) && hasBareHourDuration(normalized));
    slots.hasBreakPreference = slots.hasBreakPreference ||
      hasBreakPreference(normalized);
    slots.hasPreferredWorkWindow = slots.hasPreferredWorkWindow ||
      hasPreferredWorkWindow(normalized) ||
      (askedPreferredWindow && hasTimeAnswer(normalized));
    slots.hasTaskLimitSplitPreference = slots.hasTaskLimitSplitPreference ||
      hasTaskLimitSplitPreference(normalized, previousAssistant);
    slots.todayOnly = slots.todayOnly || hasTodayOnlySplitPreference(normalized);
    slots.dailyCapacityMinutes = slots.dailyCapacityMinutes ||
      inferDailyCapacityMinutesFromTurn(normalized, previousAssistant);
    slots.continuousMinutes = slots.continuousMinutes ||
      inferContinuousMinutesFromTurn(normalized, previousAssistant);

    if (!metaQuestion) {
      slots.hasScheduleOrDeadline = slots.hasScheduleOrDeadline ||
        hasScheduleOrDeadline(normalized);
      slots.hasFlexibleSchedule = slots.hasFlexibleSchedule ||
        hasFlexibleSchedule(normalized);
    }
  }

  const allUserText = userTexts.join("\n");
  slots.deadlineOffsetMinutes = inferDeadlineOffsetMinutes(
    allUserText,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  );
  slots.exceedsMaxDraftTasks = estimateNeededSessions(slots) > MAX_TASKS;

  return slots;
}

function isMultiSessionPlan(text) {
  return /\b(exam|test|quiz|midterm|final|study|studying|course|homework|assignment|project|presentation|paper|report)\b/.test(
    text,
  );
}

function hasTopicDetails(text) {
  return (
    /\b(topic|topics|chapter|chapters|lecture|lectures|material|materials|course|syllabus|theory|math|programming|algorithm|computer|computation)\b/.test(
      text,
    ) ||
    text.split(/\s+/).length >= 18
  );
}

function hasAvailabilityDays(text) {
  return /\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekday|weekdays|weekend|weekends|every day|everyday|daily|all days|any day|days?|work days?|study days?)\b/.test(
    text,
  );
}

function hasDailyHours(text) {
  return /\b\d+\s*(h|hr|hrs|hour|hours)\b/.test(text) ||
    /\b(hour|hours)\s*(a|per)\s*day\b/.test(text);
}

function hasContinuousStudyLimit(text) {
  return (
    /\b(continuous|continuously|straight|at once|max session|session length|focus block|pomodoro)\b/.test(
      text,
    ) ||
    /\b\d+\s*(h|hr|hrs|hour|hours|minute|minutes|min|mins)\s*(study|work|focus)?\s*(then|before)\b/.test(
      text,
    )
  );
}

function hasBreakPreference(text) {
  return /\b(break|breaks|rest|pause|pauses)\b/.test(text);
}

function hasPreferredWorkWindow(text) {
  return (
    /\b(morning|afternoon|evening|night|noon|am|pm|before|after|between|from|start|starting)\b/.test(
      text,
    ) ||
    /\b(?:at|around|from|start(?:ing)? at)\s+[0-2]?\d(?::?[0-5]\d)?\b/.test(
      text,
    )
  );
}

function hasScheduleOrDeadline(text) {
  return (
    /\b(deadline|due|exam date|target date|by|before|today|tomorrow|tonight|next week|this week)\b/.test(
      text,
    ) ||
    /\b\d{1,2}[./-]\d{1,2}(?:[./-]\d{2,4})?\b/.test(text) ||
    /\b(?:at|around|from|after|before|between|start(?:ing)?(?:\s+at)?)\s+[0-2]?\d(?::?[0-5]\d)?\b/.test(
      text,
    ) ||
    /\b([01]?\d|2[0-3]):[0-5]\d\b/.test(text) ||
    /\b([1-9]|1[0-2])\s*(am|pm)\b/.test(text)
  );
}

function hasFlexibleSchedule(text) {
  return /\b(flexible|whenever|anytime|no deadline|no due date|not urgent|doesn't matter|does not matter)\b/.test(
    text,
  );
}

function estimateNeededSessions(slots) {
  if (!slots.isMultiSessionPlan || !slots.deadlineOffsetMinutes) return 0;
  const days = slots.todayOnly
    ? 1
    : Math.max(1, Math.ceil(slots.deadlineOffsetMinutes / (24 * 60)));
  const dailyCapacity = slots.dailyCapacityMinutes || 0;
  const continuous = slots.continuousMinutes || 0;
  if (!dailyCapacity || !continuous) return 0;
  return Math.ceil((days * dailyCapacity) / continuous);
}

function isMetaPlanningQuestion(text) {
  return (
    /\?/.test(text) &&
    /\b(all of them|draft|plan|tasks?|generate|make)\b/.test(text) &&
    /\b(today|tomorrow|deadline|date|time|schedule)\b/.test(text)
  );
}

function asksForDays(text) {
  return /\b(which|what|specific|preferred)?\s*(days|study days|work days)\b/.test(
    text,
  );
}

function asksForDailyHours(text) {
  return /\b(hours? per day|how many hours|hours? can you|daily hours?)\b/.test(
    text,
  );
}

function asksForContinuousStudy(text) {
  return /\b(continuous|continuously|before (?:taking )?a break|max(?:imum)? session|how long you can work)\b/.test(
    text,
  );
}

function asksForBreaks(text) {
  return /\b(break|breaks|rest|pause|pauses)\b/.test(text);
}

function asksForPreferredWorkWindow(text) {
  return /\b(preferred (?:study|work)?\s*(?:hours|times|hour range|time range)|study hour range|work hour range|what time|start)\b/.test(
    text,
  );
}

function hasDayAnswer(text) {
  return /\b(today|tomorrow|tonight|monday|tuesday|wednesday|thursday|friday|saturday|sunday|weekday|weekdays|weekend|weekends|every day|everyday|daily|all days|any day)\b/.test(
    text,
  );
}

function hasBareHourDuration(text) {
  return /\b\d+\s*(h|hr|hrs|hour|hours)\b/.test(text);
}

function hasTimeAnswer(text) {
  return (
    /\b(morning|afternoon|evening|night|noon|am|pm|start|starting|from|after|before|between)\b/.test(
      text,
    ) ||
    /\b[0-2]?\d(?::?[0-5]\d)\b/.test(text)
  );
}

function hasTaskLimitSplitPreference(text, previousAssistant = "") {
  const wasAskedAboutLimit =
    /\b(10 tasks|ten tasks|draft up to|task limit|use the)\b/.test(
      previousAssistant,
    );
  const hasSplitAnswer =
    /\b(today only|all today|focus on today|starting from now|from now|spread|across days|available days|key milestones|milestones|first 10|first ten|next 10|next ten|summary|overview)\b/.test(
      text,
    );
  if (wasAskedAboutLimit && hasSplitAnswer) return true;
  return /\b(use|make|split|spread|focus)\b.{0,50}\b(10|ten|tasks?|today|days?|milestones?)\b/.test(
    text,
  );
}

function hasTodayOnlySplitPreference(text) {
  return /\b(today only|all today|focus on today|starting from now|from now|today)\b/.test(
    text,
  );
}

function inferDailyCapacityMinutesFromTurn(text, previousAssistant = "") {
  const direct = extractDailyCapacityMinutes(text);
  if (direct) return direct;
  if (asksForDailyHours(previousAssistant)) {
    return extractBareDurationMinutes(text, {hoursOnly: true});
  }
  return null;
}

function inferContinuousMinutesFromTurn(text, previousAssistant = "") {
  const direct = extractContinuousMinutes(text);
  if (direct) return direct;
  if (asksForContinuousStudy(previousAssistant) || asksForBreaks(previousAssistant)) {
    return extractBareDurationMinutes(text, {hoursOnly: false});
  }
  return null;
}

function extractDailyCapacityMinutes(text) {
  const match =
    text.match(/(\d+)\s*(h|hr|hrs|hour|hours)\s*(a|per|each)?\s*day/) ||
    text.match(/\b(?:can|could|able to)\s+(?:study|work|focus)\D{0,30}(\d+)\s*(h|hr|hrs|hour|hours)\b/);
  if (!match) return null;
  const hours = Number.parseInt(match[1], 10);
  if (!Number.isFinite(hours) || hours <= 0) return null;
  return Math.min(12 * 60, Math.max(30, hours * 60));
}

function extractContinuousMinutes(text) {
  const hourMatch =
    text.match(/(\d+)\s*(h|hr|hrs|hour|hours)\s*(?:study|work|focus)?\s*(then|before|straight|continuous|continuously|session)/) ||
    text.match(/(?:study|work|focus)\s*(?:for)?\s*(\d+)\s*(h|hr|hrs|hour|hours)\b/);
  if (hourMatch) {
    const hours = Number.parseInt(hourMatch[1], 10);
    if (Number.isFinite(hours) && hours > 0) return Math.min(8 * 60, hours * 60);
  }
  const minuteMatch =
    text.match(/(\d+)\s*(minute|minutes|min|mins)\s*(?:study|work|focus)?\s*(then|before|straight|continuous|continuously|session)/) ||
    text.match(/(?:study|work|focus)\s*(?:for)?\s*(\d+)\s*(minute|minutes|min|mins)\b/);
  if (minuteMatch) {
    const minutes = Number.parseInt(minuteMatch[1], 10);
    if (Number.isFinite(minutes) && minutes > 0) return Math.min(8 * 60, minutes);
  }
  return null;
}

function extractBareDurationMinutes(text, {hoursOnly}) {
  const hourMatch = text.match(/\b(\d+)\s*(h|hr|hrs|hour|hours)\b/);
  if (hourMatch) {
    const hours = Number.parseInt(hourMatch[1], 10);
    if (Number.isFinite(hours) && hours > 0) return Math.min(12 * 60, hours * 60);
  }
  if (hoursOnly) return null;
  const minuteMatch = text.match(/\b(\d+)\s*(minute|minutes|min|mins)\b/);
  if (!minuteMatch) return null;
  const minutes = Number.parseInt(minuteMatch[1], 10);
  if (!Number.isFinite(minutes) || minutes <= 0) return null;
  return Math.min(8 * 60, minutes);
}

function compactList(items) {
  if (items.length === 0) return "";
  if (items.length === 1) return items[0];
  return `${items.slice(0, -1).join(", ")}, and ${items[items.length - 1]}`;
}

function normalizeTasks(rawTasks, fallbackWorkSeconds) {
  if (!Array.isArray(rawTasks)) return [];
  const tasks = [];
  for (const raw of rawTasks.slice(0, MAX_TASKS)) {
    if (!raw || typeof raw !== "object") continue;
    const title = readText(raw.title, 80);
    if (!title) continue;
    const fallbackWorkMinutes = clampInt(
      raw.workTimeMinutes,
      Math.round(fallbackWorkSeconds / 60),
      5,
      480,
    );
    const workTimeSeconds = clampInt(
      raw.workTimeSeconds,
      fallbackWorkMinutes * 60,
      5 * 60,
      8 * 60 * 60,
    );
    tasks.push({
      title,
      description: readText(raw.description, 240),
      workTimeSeconds,
      categoryName: readText(raw.categoryName, 60) || "General",
      startOffsetMinutes: clampInt(
        raw.startOffsetMinutes,
        tasks.length * 30,
        0,
        14 * 24 * 60,
      ),
      deadlineOffsetMinutes: raw.deadlineOffsetMinutes == null
        ? null
        : clampInt(raw.deadlineOffsetMinutes, -1, -1, 30 * 24 * 60),
    });
  }
  return tasks;
}

function buildFallbackTasks({
  tasksInput,
  deadlineAnswer,
  overridesAnswer,
  additionalContext,
  defaultWorkSeconds,
  defaultBreakSeconds,
  categories,
  nowEpochMillis,
  timeZoneOffsetMinutes,
}) {
  const combined = [
    tasksInput,
    deadlineAnswer,
    overridesAnswer,
    additionalContext,
  ].join("\n");
  const categoryName = inferCategoryName(combined, categories);
  const workTimeSeconds = inferWorkSeconds(combined, defaultWorkSeconds);
  const breakSeconds = inferBreakSeconds(combined, defaultBreakSeconds);
  const deadlineOffsetMinutes = inferDeadlineOffsetMinutes(
    combined,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  );
  const goal = cleanGoalTitle(tasksInput);
  const steps = fallbackStepTemplates(goal);

  const rawTasks = steps.slice(0, MAX_TASKS).map((step, index) => ({
    title: step.title,
    description: step.description,
    workTimeSeconds,
    categoryName,
    startOffsetMinutes: Math.round(
      index * ((workTimeSeconds + breakSeconds) / 60),
    ),
    deadlineOffsetMinutes,
  }));
  return adjustPlanSchedule(rawTasks, {
    text: combined,
    defaultWorkSeconds,
    defaultBreakSeconds,
    nowEpochMillis,
    timeZoneOffsetMinutes,
    categories,
  });
}

function fallbackStepTemplates(goal) {
  const normalized = goal || "the material";
  if (isMultiSessionPlan(normalized.toLowerCase())) {
    return [
      {
        title: "Map the exam material",
        description: `List the main topics and mark what is hardest in ${normalized}.`,
      },
      {
        title: "Review core concepts",
        description: `Study the central definitions, rules, and examples for ${normalized}.`,
      },
      {
        title: "Practice representative problems",
        description: "Solve course-style questions and write down mistakes to revisit.",
      },
      {
        title: "Review definitions and proofs",
        description: `Revisit the main definitions, proof patterns, and theorem statements for ${normalized}.`,
      },
      {
        title: "Work through course examples",
        description: "Redo important examples from class and explain each step without notes.",
      },
      {
        title: "Review weak spots",
        description: "Focus on the topics that were slow, unclear, or error-prone.",
      },
      {
        title: "Build a practice question set",
        description: "Choose representative questions that cover the main exam topics.",
      },
      {
        title: "Practice under exam conditions",
        description: "Answer timed questions without notes and review the mistakes.",
      },
      {
        title: "Build a final summary sheet",
        description: "Condense the most important definitions, proofs, and patterns.",
      },
      {
        title: "Final exam review",
        description: "Summarize formulas, key ideas, and common question patterns.",
      },
    ];
  }
  return [
    {
      title: `Plan ${normalized}`,
      description: "Break the goal into the next concrete actions.",
    },
    {
      title: `Work on ${normalized}`,
      description: "Complete the main part of the task.",
    },
    {
      title: `Review ${normalized}`,
      description: "Check the result and adjust anything missing.",
    },
  ];
}

function cleanGoalTitle(text) {
  const cleaned = readText(text, 90)
    .replace(/\s+/g, " ")
    .replace(/[.?!,;:]+$/g, "")
    .trim();
  return cleaned || "your task";
}

function inferWorkSeconds(text, fallbackSeconds) {
  const lower = text.toLowerCase();
  const continuousMatch =
    lower.match(/(\d+)\s*(hour|hours|hr|hrs|h)\s*(then|straight|continuous|continuously|at once|session)/) ||
    lower.match(/(continuous|continuously|straight|at once|session)\D{0,30}(\d+)\s*(hour|hours|hr|hrs|h)/);
  if (continuousMatch) {
    const value = Number.parseInt(continuousMatch[1] || continuousMatch[2], 10);
    if (Number.isFinite(value) && value > 0) {
      return Math.min(8 * 60 * 60, Math.max(5 * 60, value * 60 * 60));
    }
  }

  const minutesMatch =
    lower.match(/(\d+)\s*(minute|minutes|min|mins)\s*(then|straight|continuous|continuously|at once|session)/) ||
    lower.match(/(continuous|continuously|straight|at once|session)\D{0,30}(\d+)\s*(minute|minutes|min|mins)/);
  if (minutesMatch) {
    const value = Number.parseInt(minutesMatch[1] || minutesMatch[2], 10);
    if (Number.isFinite(value) && value > 0) {
      return Math.min(8 * 60 * 60, Math.max(5 * 60, value * 60));
    }
  }
  return fallbackSeconds;
}

function inferBreakSeconds(text, fallbackSeconds) {
  const lower = text.toLowerCase();
  const match = lower.match(/(\d+)\s*(minute|minutes|min|mins)\s*break/);
  if (match) {
    const value = Number.parseInt(match[1], 10);
    if (Number.isFinite(value) && value >= 0) {
      return Math.min(2 * 60 * 60, value * 60);
    }
  }
  return fallbackSeconds;
}

function adjustPlanSchedule(
  tasks,
  {
    text,
    defaultWorkSeconds,
    defaultBreakSeconds,
    nowEpochMillis,
    timeZoneOffsetMinutes,
    categories,
  },
) {
  if (!Array.isArray(tasks) || tasks.length === 0) return tasks;
  const normalized = text.toLowerCase();
  if (!isMultiSessionPlan(normalized)) {
    return tasks.map((task) => ({
      ...task,
      categoryName: improveCategoryName(task.categoryName, text, categories),
    }));
  }

  const inferredDeadlineOffset = inferDeadlineOffsetMinutes(
    text,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  );
  const deadlineOffsetMinutes = inferredDeadlineOffset ||
    (hasScheduleOrDeadline(normalized) ? firstDeadlineOffset(tasks) : null);
  const improvedTasks = tasks.map((task) => ({
    ...task,
    categoryName: improveCategoryName(task.categoryName, text, categories),
    deadlineOffsetMinutes: task.deadlineOffsetMinutes ?? deadlineOffsetMinutes,
  }));
  if (!deadlineOffsetMinutes || deadlineOffsetMinutes <= 2 * 24 * 60) {
    return improvedTasks;
  }
  if (hasTodayOnlySplitPreference(normalized)) {
    return scheduleTasksToday(improvedTasks, {
      text,
      defaultWorkSeconds,
      defaultBreakSeconds,
      deadlineOffsetMinutes,
      nowEpochMillis,
      timeZoneOffsetMinutes,
    });
  }

  return spreadTasksAcrossWindow(improvedTasks, {
    text,
    defaultWorkSeconds,
    defaultBreakSeconds,
    deadlineOffsetMinutes,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  });
}

function scheduleTasksToday(
  tasks,
  {
    text,
    defaultWorkSeconds,
    defaultBreakSeconds,
    deadlineOffsetMinutes,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  },
) {
  let startOffsetMinutes = inferTodayStartOffsetMinutes(
    text,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  );
  return tasks.map((task) => {
    const scheduled = {
      ...task,
      startOffsetMinutes: Math.min(
        Math.max(0, startOffsetMinutes),
        Math.max(0, deadlineOffsetMinutes - Math.ceil(defaultWorkSeconds / 60)),
      ),
      deadlineOffsetMinutes,
    };
    const workSeconds = Number.isFinite(Number(task.workTimeSeconds))
      ? Number(task.workTimeSeconds)
      : defaultWorkSeconds;
    startOffsetMinutes += Math.max(
      5,
      Math.round((workSeconds + defaultBreakSeconds) / 60),
    );
    return scheduled;
  });
}

function buildPlanNote({text, taskCount}) {
  const count = Math.min(MAX_TASKS, Math.max(0, Number.parseInt(taskCount, 10) || 0));
  if (hasTodayOnlySplitPreference(text.toLowerCase())) {
    return `Drafted ${count} task${count === 1 ? "" : "s"} for today.`;
  }
  if (/\b(key milestones|milestones|summary|overview)\b/i.test(text)) {
    return `Drafted ${count} milestone task${count === 1 ? "" : "s"}.`;
  }
  if (/\b(spread|across days|available days)\b/i.test(text)) {
    return `Drafted ${count} task${count === 1 ? "" : "s"} across your available days.`;
  }
  if (isMultiSessionPlan(text.toLowerCase()) && count >= MAX_TASKS) {
    return `Drafted the maximum ${MAX_TASKS} tasks for this plan.`;
  }
  return `Drafted ${count} task${count === 1 ? "" : "s"}.`;
}

function spreadTasksAcrossWindow(
  tasks,
  {
    text,
    defaultWorkSeconds,
    defaultBreakSeconds,
    deadlineOffsetMinutes,
    nowEpochMillis,
    timeZoneOffsetMinutes,
  },
) {
  const preferredMinuteOfDay = inferPreferredMinuteOfDay(text);
  const dailyCapacityMinutes = inferDailyCapacityMinutes(text);
  const firstStartOffset = minutesUntilLocalMinuteOfDay(
    nowEpochMillis,
    timeZoneOffsetMinutes,
    preferredMinuteOfDay,
  );
  const availableWeekdays = inferAvailableWeekdays(text);
  const firstLocalDay = localDayNumber(nowEpochMillis, timeZoneOffsetMinutes);
  const maxDayOffset = Math.max(
    0,
    Math.floor((deadlineOffsetMinutes - firstStartOffset) / (24 * 60)),
  );
  const usableDayOffsets = [];
  for (let dayOffset = 0; dayOffset <= maxDayOffset; dayOffset += 1) {
    const weekday = positiveModulo(firstLocalDay + dayOffset + 3, 7);
    if (availableWeekdays.size === 0 || availableWeekdays.has(weekday)) {
      usableDayOffsets.push(dayOffset);
    }
  }
  if (usableDayOffsets.length === 0) usableDayOffsets.push(0);

  const scheduled = [];
  let previousDayIndex = -1;
  let usedInCurrentDay = 0;
  const blockMinutes = Math.max(
    5,
    Math.round((defaultWorkSeconds + defaultBreakSeconds) / 60),
  );

  for (let index = 0; index < tasks.length; index += 1) {
    const targetDaySlot = tasks.length === 1
      ? 0
      : Math.round((index * (usableDayOffsets.length - 1)) / (tasks.length - 1));
    let dayIndex = Math.min(targetDaySlot, usableDayOffsets.length - 1);
    if (dayIndex === previousDayIndex) {
      usedInCurrentDay += blockMinutes;
      if (usedInCurrentDay + blockMinutes > dailyCapacityMinutes) {
        dayIndex = Math.min(dayIndex + 1, usableDayOffsets.length - 1);
        usedInCurrentDay = 0;
      }
    } else {
      usedInCurrentDay = 0;
    }
    previousDayIndex = dayIndex;
    const dayOffset = usableDayOffsets[dayIndex];
    const startOffsetMinutes =
      firstStartOffset + dayOffset * 24 * 60 + usedInCurrentDay;
    scheduled.push({
      ...tasks[index],
      startOffsetMinutes: Math.min(
        Math.max(0, startOffsetMinutes),
        Math.max(0, deadlineOffsetMinutes - Math.ceil(defaultWorkSeconds / 60)),
      ),
      deadlineOffsetMinutes,
    });
  }
  return scheduled;
}

function firstDeadlineOffset(tasks) {
  for (const task of tasks) {
    const value = Number.parseInt(task.deadlineOffsetMinutes, 10);
    if (Number.isFinite(value) && value > 0) return value;
  }
  return null;
}

function inferCategoryName(text, categories) {
  const lower = text.toLowerCase();
  const matchingCategory = categories.find((category) => {
    const clean = category.trim();
    return clean && clean.toLowerCase() !== "general" &&
      lower.includes(clean.toLowerCase());
  });
  if (matchingCategory) return matchingCategory;

  const courseMatch =
    lower.match(/\btheory of computation\b/) ||
    lower.match(/\b([a-z][a-z ]{2,40})\s+(exam|test|quiz|course)\b/);
  if (courseMatch) return "Exam Preparation";
  if (/\b(exam|test|quiz|midterm|final|study|studying)\b/.test(lower)) {
    return "Exam Preparation";
  }
  if (/\b(project|presentation|report|paper)\b/.test(lower)) {
    return "Project";
  }
  if (/\b(flight|airport|travel|trip|hotel|passport|bags?|packing)\b/.test(lower)) {
    return "Travel";
  }
  if (/\b(shopping|buy|store|groceries|errand|errands)\b/.test(lower)) {
    return "Errands";
  }
  if (/\b(laundry|clean|cleaning|dishes|house|home)\b/.test(lower)) {
    return "Household";
  }
  return "General";
}

function improveCategoryName(categoryName, text, categories) {
  const clean = readText(categoryName, 60);
  if (clean && clean.toLowerCase() !== "general") return clean;
  return inferCategoryName(text, categories);
}

function inferDeadlineOffsetMinutes(text, nowEpochMillis = Date.now(), timeZoneOffsetMinutes = 0) {
  const match = text.match(/\b(\d{1,2})[./-](\d{1,2})(?:[./-](\d{2,4}))?\b/);
  if (!match) return null;

  const day = Number.parseInt(match[1], 10);
  const month = Number.parseInt(match[2], 10);
  const now = new Date(nowEpochMillis);
  const year = match[3]
    ? normalizeYear(Number.parseInt(match[3], 10))
    : localYear(nowEpochMillis, timeZoneOffsetMinutes);
  const deadlineLocalMillis =
    Date.UTC(year, month - 1, day, 20, 0, 0) - timeZoneOffsetMinutes * 60000;
  const deadline = new Date(deadlineLocalMillis);
  if (
    !Number.isFinite(deadline.getTime()) ||
    localDatePart(deadline.getTime(), timeZoneOffsetMinutes, "date") !== day ||
    localDatePart(deadline.getTime(), timeZoneOffsetMinutes, "month") !== month - 1
  ) {
    return null;
  }
  if (deadline.getTime() <= now.getTime()) {
    deadline.setUTCFullYear(deadline.getUTCFullYear() + 1);
  }
  return Math.max(0, Math.round((deadline.getTime() - now.getTime()) / 60000));
}

function normalizeYear(year) {
  if (year < 100) return 2000 + year;
  return year;
}

function inferPreferredMinuteOfDay(text) {
  const lower = text.toLowerCase();
  const timeMatch =
    lower.match(/\b(?:start(?:ing)?(?:\s+at)?|from|after|at|around)\s+([01]?\d|2[0-3])(?::?([0-5]\d))\b/) ||
    lower.match(/\b([01]?\d|2[0-3]):([0-5]\d)\s*(am|pm)?\b/) ||
    lower.match(/\b([1-9]|1[0-2])\s*(am|pm)\b/);
  if (timeMatch) {
    let hour = Number.parseInt(timeMatch[1], 10);
    const minute = Number.parseInt(
      timeMatch[3] === "am" || timeMatch[3] === "pm" ? "0" : timeMatch[2] || "0",
      10,
    );
    const meridiem =
      timeMatch[2] === "am" || timeMatch[2] === "pm"
        ? timeMatch[2]
        : timeMatch[3];
    if (meridiem === "pm" && hour < 12) hour += 12;
    if (meridiem === "am" && hour === 12) hour = 0;
    return Math.min(23 * 60 + 55, Math.max(0, hour * 60 + minute));
  }
  if (/\bmorning\b/.test(lower)) return 9 * 60;
  if (/\bafternoon\b/.test(lower)) return 13 * 60;
  if (/\bevening\b/.test(lower)) return 18 * 60;
  return 9 * 60;
}

function inferDailyCapacityMinutes(text) {
  const lower = text.toLowerCase();
  const match = lower.match(/(\d+)\s*(h|hr|hrs|hour|hours)\s*(a|per|each)?\s*day/);
  if (!match) return 6 * 60;
  const hours = Number.parseInt(match[1], 10);
  if (!Number.isFinite(hours) || hours <= 0) return 6 * 60;
  return Math.min(12 * 60, Math.max(30, hours * 60));
}

function inferAvailableWeekdays(text) {
  const lower = text.toLowerCase();
  if (/\b(all days|every day|daily|any day)\b/.test(lower)) return new Set();
  if (/\bweekdays\b/.test(lower)) return new Set([0, 1, 2, 3, 4]);
  if (/\bweekends\b/.test(lower)) return new Set([5, 6]);
  const names = [
    ["monday", 0],
    ["tuesday", 1],
    ["wednesday", 2],
    ["thursday", 3],
    ["friday", 4],
    ["saturday", 5],
    ["sunday", 6],
  ];
  const result = new Set();
  for (const [name, value] of names) {
    if (lower.includes(name)) result.add(value);
  }
  return result;
}

function minutesUntilLocalMinuteOfDay(
  nowEpochMillis,
  timeZoneOffsetMinutes,
  minuteOfDay,
) {
  const local = new Date(nowEpochMillis + timeZoneOffsetMinutes * 60000);
  const currentMinute = local.getUTCHours() * 60 + local.getUTCMinutes();
  let delta = minuteOfDay - currentMinute;
  if (delta <= 5) delta += 24 * 60;
  return delta;
}

function inferTodayStartOffsetMinutes(
  text,
  nowEpochMillis,
  timeZoneOffsetMinutes,
) {
  const lower = text.toLowerCase();
  if (/\b(now|from now|starting from now)\b/.test(lower)) return 0;
  const preferredMinuteOfDay = inferPreferredMinuteOfDay(text);
  const local = new Date(nowEpochMillis + timeZoneOffsetMinutes * 60000);
  const currentMinute = local.getUTCHours() * 60 + local.getUTCMinutes();
  const delta = preferredMinuteOfDay - currentMinute;
  return delta > 5 ? delta : 0;
}

function localDayNumber(epochMillis, timeZoneOffsetMinutes) {
  return Math.floor((epochMillis + timeZoneOffsetMinutes * 60000) / 86400000);
}

function localYear(epochMillis, timeZoneOffsetMinutes) {
  return new Date(epochMillis + timeZoneOffsetMinutes * 60000).getUTCFullYear();
}

function localDatePart(epochMillis, timeZoneOffsetMinutes, part) {
  const local = new Date(epochMillis + timeZoneOffsetMinutes * 60000);
  if (part === "date") return local.getUTCDate();
  if (part === "month") return local.getUTCMonth();
  return null;
}

function positiveModulo(value, mod) {
  return ((value % mod) + mod) % mod;
}

function formatLocalTimestamp(epochMillis, timeZoneOffsetMinutes) {
  const local = new Date(epochMillis + timeZoneOffsetMinutes * 60000);
  const pad = (value) => String(value).padStart(2, "0");
  return [
    local.getUTCFullYear(),
    "-",
    pad(local.getUTCMonth() + 1),
    "-",
    pad(local.getUTCDate()),
    " ",
    pad(local.getUTCHours()),
    ":",
    pad(local.getUTCMinutes()),
  ].join("");
}

function titleCase(value) {
  return readText(value, 60)
    .split(/\s+/)
    .filter(Boolean)
    .map((word) => word.charAt(0).toUpperCase() + word.slice(1).toLowerCase())
    .join(" ");
}

function parseAiJson(text) {
  if (!text) throw new Error("Empty AI response.");
  const trimmed = text.trim();
  try {
    return JSON.parse(trimmed);
  } catch (_) {
    const start = trimmed.indexOf("{");
    const end = trimmed.lastIndexOf("}");
    if (start < 0 || end <= start) throw new Error("AI response was not JSON.");
    return JSON.parse(trimmed.slice(start, end + 1));
  }
}

function responseText(result) {
  if (!result) return "";
  if (typeof result.text === "function") return result.text();
  if (typeof result.text === "string") return result.text;
  const parts =
    result.candidates &&
    result.candidates[0] &&
    result.candidates[0].content &&
    result.candidates[0].content.parts;
  if (!Array.isArray(parts)) return "";
  return parts
    .map((part) => (typeof part.text === "string" ? part.text : ""))
    .join("");
}

function readText(value, maxLength) {
  if (typeof value !== "string") return "";
  return value.trim().slice(0, maxLength);
}

function readStringList(value, maxItems) {
  if (!Array.isArray(value)) return [];
  return value
    .map((entry) => readText(entry, 60))
    .filter(Boolean)
    .slice(0, maxItems);
}

function readChatMessages(value) {
  if (!Array.isArray(value)) return [];
  return value
    .map((entry) => {
      if (!entry || typeof entry !== "object") return null;
      const role = entry.role === "assistant" ? "assistant" : "user";
      const text = readText(entry.text, 1200);
      return text ? { role, text } : null;
    })
    .filter(Boolean)
    .slice(-MAX_CHAT_MESSAGES);
}

function clampInt(value, fallback, min, max) {
  const parsed = Number.parseInt(value, 10);
  if (!Number.isFinite(parsed)) return fallback;
  return Math.min(max, Math.max(min, parsed));
}

function projectId() {
  return (
    process.env.GOOGLE_CLOUD_PROJECT ||
    process.env.GCLOUD_PROJECT ||
    process.env.GCP_PROJECT ||
    ""
  );
}
