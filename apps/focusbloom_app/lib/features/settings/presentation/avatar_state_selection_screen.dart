import 'package:flutter/material.dart';

import '../../../shared/avatar/avatar_asset_catalog.dart';
import '../../../shared/avatar/avatar_inventory_service.dart';
import '../../../shared/avatar/avatar_shop_catalog.dart';
import '../../../shared/models/avatar_selection_draft.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/avatar_square_tile.dart';

class AvatarStateSelectionScreen extends StatefulWidget {
  const AvatarStateSelectionScreen({
    super.key,
    required this.avatarId,
    required this.initialSelection,
    required this.inventory,
  });

  final String avatarId;
  final AvatarSelectionDraft initialSelection;
  final AvatarInventory inventory;

  @override
  State<AvatarStateSelectionScreen> createState() =>
      _AvatarStateSelectionScreenState();
}

class _AvatarStateSelectionScreenState
    extends State<AvatarStateSelectionScreen> {
  late AvatarSelectionDraft _selection;

  @override
  void initState() {
    super.initState();
    _selection = widget.initialSelection;
  }

  List<String> _variants(AvatarVisualState state) {
    final variants = widget.inventory
        .variantsForState(avatarId: widget.avatarId, state: state)
        .toList(growable: false);
    variants.sort();
    return variants;
  }

  String _titleForState(AvatarVisualState state) {
    switch (state) {
      case AvatarVisualState.idle:
        return 'Idle';
      case AvatarVisualState.focused:
        return 'Focused';
      case AvatarVisualState.celebrating:
        return 'Celebrating';
    }
  }

  Widget _section({
    required AvatarVisualState state,
    required String selectedVariant,
    required ValueChanged<String> onSelect,
  }) {
    final variants = _variants(state);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _titleForState(state),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          itemCount: variants.length,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.92,
          ),
          itemBuilder: (context, index) {
            final variant = variants[index];
            return AvatarSquareTile(
              title: AvatarShopCatalog.variantLabel(
                avatarId: widget.avatarId,
                state: state,
                variant: variant,
              ),
              avatarId: widget.avatarId,
              state: state,
              variant: variant,
              onTap: () => onSelect(variant),
              selected: variant == selectedVariant,
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: AvatarShopCatalog.avatarName(widget.avatarId),
      currentRoute: AppRoutes.settings,
      popToRootOnBack: false,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: NotificationListener<OverscrollIndicatorNotification>(
                onNotification: (notification) {
                  notification.disallowIndicator();
                  return true;
                },
                child: ListView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                  children: [
                    _section(
                      state: AvatarVisualState.idle,
                      selectedVariant: _selection.idleVariant,
                      onSelect: (variant) {
                        setState(() {
                          _selection = _selection.copyWith(idleVariant: variant);
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    _section(
                      state: AvatarVisualState.focused,
                      selectedVariant: _selection.focusedVariant,
                      onSelect: (variant) {
                        setState(() {
                          _selection = _selection.copyWith(
                            focusedVariant: variant,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    _section(
                      state: AvatarVisualState.celebrating,
                      selectedVariant: _selection.celebratingVariant,
                      onSelect: (variant) {
                        setState(() {
                          _selection = _selection.copyWith(
                            celebratingVariant: variant,
                          );
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(_selection),
                  icon: const Icon(Icons.check),
                  label: const Text('Apply Avatar Selection'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
