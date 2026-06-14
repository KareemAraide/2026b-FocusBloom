import 'package:flutter/material.dart';

import '../avatar/avatar_asset_catalog.dart';
import 'history_event.dart';
import 'history_list_filter.dart';
import 'task_list_filter.dart';

enum AppThemeSetting { system, light, dark }

enum AppPaletteSetting { blue, green, purple, pink, orange, custom }

extension AppThemeSettingX on AppThemeSetting {
  ThemeMode get toThemeMode => switch (this) {
    AppThemeSetting.system => ThemeMode.system,
    AppThemeSetting.light => ThemeMode.light,
    AppThemeSetting.dark => ThemeMode.dark,
  };

  String get firestoreValue => switch (this) {
    AppThemeSetting.system => 'system',
    AppThemeSetting.light => 'light',
    AppThemeSetting.dark => 'dark',
  };

  String get label => switch (this) {
    AppThemeSetting.system => 'Device Theme',
    AppThemeSetting.light => 'Light',
    AppThemeSetting.dark => 'Dark',
  };

  static AppThemeSetting fromFirestore(String? value) {
    return switch (value) {
      'light' => AppThemeSetting.light,
      'dark' => AppThemeSetting.dark,
      _ => AppThemeSetting.system,
    };
  }
}

extension AppPaletteSettingX on AppPaletteSetting {
  String get firestoreValue => switch (this) {
    AppPaletteSetting.blue => 'blue',
    AppPaletteSetting.green => 'green',
    AppPaletteSetting.purple => 'purple',
    AppPaletteSetting.pink => 'pink',
    AppPaletteSetting.orange => 'orange',
    AppPaletteSetting.custom => 'custom',
  };

  String get label => switch (this) {
    AppPaletteSetting.blue => 'Blue',
    AppPaletteSetting.green => 'Green',
    AppPaletteSetting.purple => 'Purple',
    AppPaletteSetting.pink => 'Pink',
    AppPaletteSetting.orange => 'Orange',
    AppPaletteSetting.custom => 'Custom',
  };

  Color get seedColor => switch (this) {
    AppPaletteSetting.blue => Colors.blue,
    AppPaletteSetting.green => Colors.teal,
    AppPaletteSetting.purple => Colors.purple,
    AppPaletteSetting.pink => Colors.pink,
    AppPaletteSetting.orange => Colors.deepOrange,
    AppPaletteSetting.custom => Colors.blue,
  };

  static AppPaletteSetting fromFirestore(String? value) {
    return switch (value) {
      'green' => AppPaletteSetting.green,
      'blue' => AppPaletteSetting.blue,
      'purple' => AppPaletteSetting.purple,
      'pink' => AppPaletteSetting.pink,
      'orange' => AppPaletteSetting.orange,
      'custom' => AppPaletteSetting.custom,
      _ => AppPaletteSetting.blue,
    };
  }
}

enum HomeFeedScope { today, next3Days, next7Days, allUpcoming }

extension HomeFeedScopeX on HomeFeedScope {
  String get firestoreValue => switch (this) {
    HomeFeedScope.today => 'today',
    HomeFeedScope.next3Days => 'next_3_days',
    HomeFeedScope.next7Days => 'next_7_days',
    HomeFeedScope.allUpcoming => 'all_upcoming',
  };

  String get label => switch (this) {
    HomeFeedScope.today => 'Today',
    HomeFeedScope.next3Days => 'Next 3 days',
    HomeFeedScope.next7Days => 'Next 7 days',
    HomeFeedScope.allUpcoming => 'All upcoming',
  };

  static HomeFeedScope fromFirestore(String? value) {
    return switch (value) {
      'today' => HomeFeedScope.today,
      'next_7_days' => HomeFeedScope.next7Days,
      'all_upcoming' => HomeFeedScope.allUpcoming,
      _ => HomeFeedScope.next3Days,
    };
  }
}

class AppSettings {
  const AppSettings({
    required this.theme,
    required this.palette,
    this.customSeedColorValue,
    required this.defaultStandaloneTimerSeconds,
    required this.defaultTaskWorkTimeSeconds,
    required this.defaultTaskFilterCompletion,
    required this.defaultTaskFilterCategoryIds,
    required this.defaultHistoryFilterCategory,
    required this.defaultHistoryFilterFrom,
    required this.defaultHistoryFilterTo,
    required this.defaultFocusModeEnabled,
    required this.defaultFocusModeStrictMode,
    required this.defaultFocusModeUseDoNotDisturb,
    required this.defaultFocusModeTargetRingerMode,
    required this.defaultFocusModeBlockedApps,
    required this.defaultAiPlanSessionSeconds,
    required this.defaultAiPlanBreakSeconds,
    required this.defaultAiPlanPersonalPreference,
    required this.defaultHomeFeedShowAllTasks,
    required this.defaultHomeFeedUpcomingDays,
    required this.defaultHomeFeedShowCompletedToday,
    required this.selectedAvatarId,
    required this.selectedIdleVariant,
    required this.selectedFocusedVariant,
    required this.selectedCelebratingVariant,
  });

  static const int kDefaultFocusSeconds = 30 * 60;
  static const int kDefaultStandaloneTimerSeconds = 0;

  static const AppSettings defaults = AppSettings(
    theme: AppThemeSetting.system,
    palette: AppPaletteSetting.blue,
    customSeedColorValue: null,
    defaultStandaloneTimerSeconds: kDefaultStandaloneTimerSeconds,
    defaultTaskWorkTimeSeconds: kDefaultFocusSeconds,
    defaultTaskFilterCompletion: CompletionFilter.all,
    defaultTaskFilterCategoryIds: <String>{},
    defaultHistoryFilterCategory: HistoryCategoryFilter.all,
    defaultHistoryFilterFrom: null,
    defaultHistoryFilterTo: null,
    defaultFocusModeEnabled: false,
    defaultFocusModeStrictMode: false,
    defaultFocusModeUseDoNotDisturb: false,
    defaultFocusModeTargetRingerMode: 'keep',
    defaultFocusModeBlockedApps: <String>{},
    defaultAiPlanSessionSeconds: kDefaultFocusSeconds,
    defaultAiPlanBreakSeconds: 10 * 60,
    defaultAiPlanPersonalPreference: '',
    defaultHomeFeedShowAllTasks: false,
    defaultHomeFeedUpcomingDays: 3,
    defaultHomeFeedShowCompletedToday: true,
    selectedAvatarId: AvatarAssetCatalog.defaultAvatarId,
    selectedIdleVariant: AvatarAssetCatalog.defaultVariant,
    selectedFocusedVariant: AvatarAssetCatalog.defaultVariant,
    selectedCelebratingVariant: AvatarAssetCatalog.defaultVariant,
  );

  final AppThemeSetting theme;
  final AppPaletteSetting palette;
  final int? customSeedColorValue;
  final int defaultStandaloneTimerSeconds;
  final int defaultTaskWorkTimeSeconds;
  final CompletionFilter defaultTaskFilterCompletion;
  final Set<String> defaultTaskFilterCategoryIds;
  final HistoryCategoryFilter defaultHistoryFilterCategory;
  final DateTime? defaultHistoryFilterFrom;
  final DateTime? defaultHistoryFilterTo;
  final bool defaultFocusModeEnabled;
  final bool defaultFocusModeStrictMode;
  final bool defaultFocusModeUseDoNotDisturb;
  final String defaultFocusModeTargetRingerMode;
  final Set<String> defaultFocusModeBlockedApps;
  final int defaultAiPlanSessionSeconds;
  final int defaultAiPlanBreakSeconds;
  final String defaultAiPlanPersonalPreference;
  final bool defaultHomeFeedShowAllTasks;
  final int defaultHomeFeedUpcomingDays;
  final bool defaultHomeFeedShowCompletedToday;
  final String selectedAvatarId;
  final String selectedIdleVariant;
  final String selectedFocusedVariant;
  final String selectedCelebratingVariant;

  AppSettings copyWith({
    AppThemeSetting? theme,
    AppPaletteSetting? palette,
    int? customSeedColorValue,
    bool clearCustomSeedColor = false,
    int? defaultStandaloneTimerSeconds,
    int? defaultTaskWorkTimeSeconds,
    CompletionFilter? defaultTaskFilterCompletion,
    Set<String>? defaultTaskFilterCategoryIds,
    HistoryCategoryFilter? defaultHistoryFilterCategory,
    DateTime? defaultHistoryFilterFrom,
    DateTime? defaultHistoryFilterTo,
    bool? defaultFocusModeEnabled,
    bool? defaultFocusModeStrictMode,
    bool? defaultFocusModeUseDoNotDisturb,
    String? defaultFocusModeTargetRingerMode,
    Set<String>? defaultFocusModeBlockedApps,
    int? defaultAiPlanSessionSeconds,
    int? defaultAiPlanBreakSeconds,
    String? defaultAiPlanPersonalPreference,
    bool? defaultHomeFeedShowAllTasks,
    int? defaultHomeFeedUpcomingDays,
    bool? defaultHomeFeedShowCompletedToday,
    String? selectedAvatarId,
    String? selectedIdleVariant,
    String? selectedFocusedVariant,
    String? selectedCelebratingVariant,
    bool clearHistoryFrom = false,
    bool clearHistoryTo = false,
  }) {
    return AppSettings(
      theme: theme ?? this.theme,
      palette: palette ?? this.palette,
      customSeedColorValue: clearCustomSeedColor
          ? null
          : (customSeedColorValue ?? this.customSeedColorValue),
      defaultStandaloneTimerSeconds:
          defaultStandaloneTimerSeconds ?? this.defaultStandaloneTimerSeconds,
      defaultTaskWorkTimeSeconds:
          defaultTaskWorkTimeSeconds ?? this.defaultTaskWorkTimeSeconds,
      defaultTaskFilterCompletion:
          defaultTaskFilterCompletion ?? this.defaultTaskFilterCompletion,
      defaultTaskFilterCategoryIds:
          defaultTaskFilterCategoryIds ?? this.defaultTaskFilterCategoryIds,
      defaultHistoryFilterCategory:
          defaultHistoryFilterCategory ?? this.defaultHistoryFilterCategory,
      defaultHistoryFilterFrom: clearHistoryFrom
          ? null
          : (defaultHistoryFilterFrom ?? this.defaultHistoryFilterFrom),
      defaultHistoryFilterTo: clearHistoryTo
          ? null
          : (defaultHistoryFilterTo ?? this.defaultHistoryFilterTo),
      defaultFocusModeEnabled:
          defaultFocusModeEnabled ?? this.defaultFocusModeEnabled,
      defaultFocusModeStrictMode:
          defaultFocusModeStrictMode ?? this.defaultFocusModeStrictMode,
      defaultFocusModeUseDoNotDisturb:
          defaultFocusModeUseDoNotDisturb ??
          this.defaultFocusModeUseDoNotDisturb,
      defaultFocusModeTargetRingerMode:
          defaultFocusModeTargetRingerMode ??
          this.defaultFocusModeTargetRingerMode,
      defaultFocusModeBlockedApps:
          defaultFocusModeBlockedApps ?? this.defaultFocusModeBlockedApps,
      defaultAiPlanSessionSeconds:
          defaultAiPlanSessionSeconds ?? this.defaultAiPlanSessionSeconds,
      defaultAiPlanBreakSeconds:
          defaultAiPlanBreakSeconds ?? this.defaultAiPlanBreakSeconds,
      defaultAiPlanPersonalPreference:
          defaultAiPlanPersonalPreference ??
          this.defaultAiPlanPersonalPreference,
      defaultHomeFeedShowAllTasks:
          defaultHomeFeedShowAllTasks ?? this.defaultHomeFeedShowAllTasks,
      defaultHomeFeedUpcomingDays:
          defaultHomeFeedUpcomingDays ?? this.defaultHomeFeedUpcomingDays,
      defaultHomeFeedShowCompletedToday:
          defaultHomeFeedShowCompletedToday ??
          this.defaultHomeFeedShowCompletedToday,
      selectedAvatarId: selectedAvatarId ?? this.selectedAvatarId,
      selectedIdleVariant: selectedIdleVariant ?? this.selectedIdleVariant,
      selectedFocusedVariant:
          selectedFocusedVariant ?? this.selectedFocusedVariant,
      selectedCelebratingVariant:
          selectedCelebratingVariant ?? this.selectedCelebratingVariant,
    );
  }

  TaskListFilter get defaultTaskFilter => TaskListFilter(
    completion: defaultTaskFilterCompletion,
    categoryIds: defaultTaskFilterCategoryIds,
  );

  HistoryListFilter get defaultHistoryFilter => HistoryListFilter(
    category: defaultHistoryFilterCategory,
    from: defaultHistoryFilterFrom,
    to: defaultHistoryFilterTo,
  );

  Color get resolvedSeedColor {
    if (palette == AppPaletteSetting.custom && customSeedColorValue != null) {
      return Color(customSeedColorValue!);
    }
    return palette.seedColor;
  }

  Map<String, dynamic> toFirestoreMap() {
    return <String, dynamic>{
      'themeMode': theme.firestoreValue,
      'palette': palette.firestoreValue,
      'customSeedColorValue': customSeedColorValue,
      'defaultStandaloneTimerSeconds': defaultStandaloneTimerSeconds,
      'defaultTaskWorkTimeSeconds': defaultTaskWorkTimeSeconds,
      'defaultTaskFilter': <String, dynamic>{
        'completion': _completionToFirestore(defaultTaskFilterCompletion),
        'categoryIds': defaultTaskFilterCategoryIds.toList(growable: false),
      },
      'defaultHistoryFilter': <String, dynamic>{
        'category': _historyCategoryToFirestore(defaultHistoryFilterCategory),
        'from': defaultHistoryFilterFrom?.toIso8601String(),
        'to': defaultHistoryFilterTo?.toIso8601String(),
      },
      'defaultFocusMode': <String, dynamic>{
        'enabled': defaultFocusModeEnabled,
        'strictMode': defaultFocusModeStrictMode,
        'useDoNotDisturb': defaultFocusModeUseDoNotDisturb,
        'targetRingerMode': defaultFocusModeTargetRingerMode,
        'blockedApps': defaultFocusModeBlockedApps.toList(growable: false),
      },
      'defaultAiPlan': <String, dynamic>{
        'sessionSeconds': defaultAiPlanSessionSeconds,
        'breakSeconds': defaultAiPlanBreakSeconds,
        'personalPreference': defaultAiPlanPersonalPreference,
      },
      'defaultHomeFeed': <String, dynamic>{
        'showAllTasks': defaultHomeFeedShowAllTasks,
        'upcomingDays': defaultHomeFeedUpcomingDays,
        'showCompletedToday': defaultHomeFeedShowCompletedToday,
      },
      'avatarSelection': <String, dynamic>{
        'avatarId': selectedAvatarId,
        'idleVariant': selectedIdleVariant,
        'focusedVariant': selectedFocusedVariant,
        'celebratingVariant': selectedCelebratingVariant,
      },
    };
  }

  static AppSettings fromFirestoreMap(Map<String, dynamic>? map) {
    if (map == null) return defaults;

    final taskFilterMap = _asStringKeyedMap(map['defaultTaskFilter']);
    final historyFilterMap = _asStringKeyedMap(map['defaultHistoryFilter']);
    final focusModeMap = _asStringKeyedMap(map['defaultFocusMode']);
    final aiPlanMap = _asStringKeyedMap(map['defaultAiPlan']);
    final homeFeedMap = _asStringKeyedMap(map['defaultHomeFeed']);
    final avatarSelectionMap = _asStringKeyedMap(map['avatarSelection']);

    final standaloneSeconds = _clampStandaloneSeconds(
      _readInt(
        map['defaultStandaloneTimerSeconds'],
        defaults.defaultStandaloneTimerSeconds,
      ),
    );
    final taskWorkSeconds = _clampTaskWorkSeconds(
      _readInt(
        map['defaultTaskWorkTimeSeconds'],
        defaults.defaultTaskWorkTimeSeconds,
      ),
    );
    final aiSessionSeconds = _clampAiSessionSeconds(
      _readInt(
        aiPlanMap?['sessionSeconds'],
        defaults.defaultAiPlanSessionSeconds,
      ),
    );
    final aiBreakSeconds = _clampAiBreakSeconds(
      _readInt(aiPlanMap?['breakSeconds'], defaults.defaultAiPlanBreakSeconds),
    );

    final categoryIds = <String>{};
    final rawIds = taskFilterMap?['categoryIds'];
    if (rawIds is List) {
      for (final value in rawIds) {
        final text = value is String ? value.trim() : '';
        if (text.isNotEmpty) categoryIds.add(text);
      }
    }

    final blockedApps = <String>{};
    final rawBlockedApps = focusModeMap?['blockedApps'];
    if (rawBlockedApps is List) {
      for (final value in rawBlockedApps) {
        final text = value is String ? value.trim() : '';
        if (text.isNotEmpty) blockedApps.add(text);
      }
    }

    final selectedAvatarId = AvatarAssetCatalog.normalizedAvatarId(
      _readNonEmptyText(
        avatarSelectionMap?['avatarId'],
        AvatarAssetCatalog.defaultAvatarId,
      ),
    );
    final selectedIdleVariant = AvatarAssetCatalog.normalizedVariant(
      avatarId: selectedAvatarId,
      state: AvatarVisualState.idle,
      variant: _readNonEmptyText(
        avatarSelectionMap?['idleVariant'],
        AvatarAssetCatalog.defaultVariant,
      ),
    );
    final selectedFocusedVariant = AvatarAssetCatalog.normalizedVariant(
      avatarId: selectedAvatarId,
      state: AvatarVisualState.focused,
      variant: _readNonEmptyText(
        avatarSelectionMap?['focusedVariant'],
        AvatarAssetCatalog.defaultVariant,
      ),
    );
    final selectedCelebratingVariant = AvatarAssetCatalog.normalizedVariant(
      avatarId: selectedAvatarId,
      state: AvatarVisualState.celebrating,
      variant: _readNonEmptyText(
        avatarSelectionMap?['celebratingVariant'],
        AvatarAssetCatalog.defaultVariant,
      ),
    );

    return AppSettings(
      theme: AppThemeSettingX.fromFirestore(map['themeMode'] as String?),
      palette: AppPaletteSettingX.fromFirestore(map['palette'] as String?),
      customSeedColorValue: _readCustomSeedColor(map['customSeedColorValue']),
      defaultStandaloneTimerSeconds: standaloneSeconds,
      defaultTaskWorkTimeSeconds: taskWorkSeconds,
      defaultTaskFilterCompletion: _completionFromFirestore(
        taskFilterMap?['completion'] as String?,
      ),
      defaultTaskFilterCategoryIds: categoryIds,
      defaultHistoryFilterCategory: _historyCategoryFromFirestore(
        historyFilterMap?['category'] as String?,
      ),
      defaultHistoryFilterFrom: _readIsoDateTime(historyFilterMap?['from']),
      defaultHistoryFilterTo: _readIsoDateTime(historyFilterMap?['to']),
      defaultFocusModeEnabled: focusModeMap?['enabled'] == true,
      defaultFocusModeStrictMode: focusModeMap?['strictMode'] == true,
      defaultFocusModeUseDoNotDisturb: focusModeMap?['useDoNotDisturb'] == true,
      defaultFocusModeTargetRingerMode: _readFocusRingerMode(
        focusModeMap?['targetRingerMode'],
      ),
      defaultFocusModeBlockedApps: blockedApps,
      defaultAiPlanSessionSeconds: aiSessionSeconds,
      defaultAiPlanBreakSeconds: aiBreakSeconds,
      defaultAiPlanPersonalPreference: _readText(
        aiPlanMap?['personalPreference'],
      ),
      defaultHomeFeedShowAllTasks: homeFeedMap?['showAllTasks'] == true,
      defaultHomeFeedUpcomingDays: _clampHomeFeedDays(
        homeFeedMap?['upcomingDays'],
        legacyScopeValue: homeFeedMap?['scope'],
      ),
      defaultHomeFeedShowCompletedToday:
          homeFeedMap?['showCompletedToday'] != false,
      selectedAvatarId: selectedAvatarId,
      selectedIdleVariant: selectedIdleVariant,
      selectedFocusedVariant: selectedFocusedVariant,
      selectedCelebratingVariant: selectedCelebratingVariant,
    );
  }

  static Map<String, dynamic>? _asStringKeyedMap(dynamic value) {
    if (value is! Map) return null;
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) continue;
      result[key] = entry.value;
    }
    return result;
  }

  static int _readInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return fallback;
  }

  static String _readFocusRingerMode(dynamic value) {
    final raw = value is String ? value.trim() : '';
    return switch (raw) {
      'normal' => 'normal',
      'vibrate' => 'vibrate',
      'silent' => 'silent',
      _ => 'keep',
    };
  }

  static int _clampStandaloneSeconds(int value) {
    const maxSeconds = 99 * 3600 + 59 * 60 + 59;
    return value.clamp(0, maxSeconds);
  }

  static int _clampTaskWorkSeconds(int value) {
    if (value <= 0) return kDefaultFocusSeconds;
    const maxSeconds = 99 * 3600 + 59 * 60 + 59;
    return value.clamp(1, maxSeconds);
  }

  static int _clampAiSessionSeconds(int value) {
    if (value <= 0) return kDefaultFocusSeconds;
    const maxSeconds = 99 * 3600 + 59 * 60 + 59;
    return value.clamp(1, maxSeconds);
  }

  static int _clampAiBreakSeconds(int value) {
    if (value < 0) return 0;
    const maxSeconds = 99 * 3600 + 59 * 60 + 59;
    return value.clamp(0, maxSeconds);
  }

  static int _clampHomeFeedDays(dynamic value, {dynamic legacyScopeValue}) {
    int days;
    if (value is int) {
      days = value;
    } else if (value is num) {
      days = value.toInt();
    } else {
      days = _legacyScopeToDays(legacyScopeValue);
    }
    if (days <= 0) return 3;
    return days.clamp(1, 365);
  }

  static int _legacyScopeToDays(dynamic value) {
    final scope = HomeFeedScopeX.fromFirestore(value as String?);
    return switch (scope) {
      HomeFeedScope.today => 1,
      HomeFeedScope.next3Days => 3,
      HomeFeedScope.next7Days => 7,
      HomeFeedScope.allUpcoming => 30,
    };
  }

  static DateTime? _readIsoDateTime(dynamic value) {
    if (value is! String || value.trim().isEmpty) return null;
    return DateTime.tryParse(value.trim());
  }

  static int? _readCustomSeedColor(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }

  static String _readNonEmptyText(dynamic value, String fallback) {
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return fallback;
  }

  static String _readText(dynamic value) {
    if (value is String) return value.trim();
    return '';
  }

  static String _completionToFirestore(CompletionFilter completion) {
    return switch (completion) {
      CompletionFilter.all => 'all',
      CompletionFilter.completed => 'completed',
      CompletionFilter.uncompleted => 'uncompleted',
    };
  }

  static CompletionFilter _completionFromFirestore(String? value) {
    return switch (value) {
      'completed' => CompletionFilter.completed,
      'uncompleted' => CompletionFilter.uncompleted,
      _ => CompletionFilter.all,
    };
  }

  static HistoryCategoryFilter _historyCategoryFromFirestore(String? value) {
    return switch (value) {
      'tasks' => HistoryCategoryFilter.tasks,
      'gold_shop' => HistoryCategoryFilter.goldShop,
      'avatar' => HistoryCategoryFilter.avatar,
      'user_settings' => HistoryCategoryFilter.userSettings,
      _ => HistoryCategoryFilter.all,
    };
  }

  static String _historyCategoryToFirestore(HistoryCategoryFilter value) {
    return switch (value) {
      HistoryCategoryFilter.all => 'all',
      HistoryCategoryFilter.tasks => 'tasks',
      HistoryCategoryFilter.goldShop => 'gold_shop',
      HistoryCategoryFilter.avatar => 'avatar',
      HistoryCategoryFilter.userSettings => 'user_settings',
    };
  }
}
