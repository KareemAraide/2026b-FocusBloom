import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/presentation/widgets/home_avatar.dart';

class TimerCompletionScreen extends StatefulWidget {
  const TimerCompletionScreen({
    super.key,
    required this.earnedGold,
    required this.linkedTaskCompleted,
    this.lifeDelta,
    this.title,
    this.message,
    this.buttonText = 'OK, reset timer',
    this.avatarState = AvatarVisualState.celebrating,
    this.showConfetti = true,
  });

  final double earnedGold;
  final bool linkedTaskCompleted;
  final double? lifeDelta;
  final String? title;
  final String? message;
  final String buttonText;
  final AvatarVisualState avatarState;
  final bool showConfetti;

  @override
  State<TimerCompletionScreen> createState() => _TimerCompletionScreenState();
}

class _TimerCompletionScreenState extends State<TimerCompletionScreen> {
  late final ConfettiController _confettiController;

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(
      duration: const Duration(seconds: 3),
    );
    if (widget.showConfetti) {
      _confettiController.play();
    }
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultMessage = widget.linkedTaskCompleted
        ? 'Task completed.\n${_formatGoldDelta(widget.earnedGold)}\n${_formatLifeDelta(widget.lifeDelta)}'
        : '${_formatGoldDelta(widget.earnedGold)}\n${_formatLifeDelta(widget.lifeDelta)}';
    return Scaffold(
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  theme.colorScheme.surfaceContainerLowest,
                  theme.colorScheme.surface,
                ],
              ),
            ),
          ),
          if (widget.showConfetti)
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confettiController,
                blastDirectionality: BlastDirectionality.explosive,
                shouldLoop: false,
                maxBlastForce: 24,
                minBlastForce: 10,
                emissionFrequency: 0.08,
                numberOfParticles: 20,
                gravity: 0.18,
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              child: Column(
                children: [
                  const Spacer(),
                  HomeAvatar(
                    size: 250,
                    showFrame: false,
                    animateMotion: false,
                    animateStateSwap: false,
                    stateOverride: widget.avatarState,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    widget.title ?? 'Great job!',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.message ?? defaultMessage,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium,
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(widget.buttonText),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatGoldDelta(double amount) {
    if (amount > 0) {
      return 'You earned ${amount.toStringAsFixed(2)} gold.';
    }
    if (amount < 0) {
      return 'You lost ${amount.abs().toStringAsFixed(2)} gold.';
    }
    return 'Gold stayed the same.';
  }

  String _formatLifeDelta(double? amount) {
    if (amount == null || amount.abs() < 0.01) {
      return 'Your Life stayed steady.';
    }
    if (amount > 0) {
      return 'Your Life increased by ${amount.toStringAsFixed(2)}.';
    }
    return 'Your Life decreased by ${amount.abs().toStringAsFixed(2)}.';
  }
}
