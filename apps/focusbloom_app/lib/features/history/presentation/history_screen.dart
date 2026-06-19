import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../shared/data/history_service.dart';
import '../../../shared/models/history_event.dart';
import '../../../shared/models/history_list_filter.dart';
import '../../../shared/navigation/app_route_observer.dart';
import '../../../shared/navigation/app_routes.dart';
import '../../../shared/presentation/widgets/app_filter_row.dart';
import '../../../shared/presentation/widgets/app_scaffold.dart';
import '../../../shared/presentation/widgets/history_filters_sheet.dart';
import '../../../shared/state/app_settings_store.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with RouteAware {
  static const int _pageSize = 20;

  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final List<HistoryEvent> _events = <HistoryEvent>[];

  HistoryListFilter _filter =
      AppSettingsStore.instance.settings.defaultHistoryFilter;
  QueryDocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _isLoadingInitial = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  String? _errorText;
  PageRoute<dynamic>? _subscribedRoute;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitial();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPush() {
    _resetFilterAndReload();
  }

  @override
  void didPopNext() {
    _resetFilterAndReload();
  }

  void _resetFilterAndReload() {
    if (!mounted) return;
    final nextFilter = AppSettingsStore.instance.settings.defaultHistoryFilter;
    _searchController.text = nextFilter.searchQuery;
    setState(() {
      _filter = nextFilter;
    });
    _loadInitial();
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore || !_hasMore) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 280) {
      _loadMore();
    }
  }

  Future<void> _loadInitial() async {
    setState(() {
      _isLoadingInitial = true;
      _isLoadingMore = false;
      _hasMore = true;
      _cursor = null;
      _events.clear();
      _errorText = null;
    });
    await _loadMore(reset: true);
  }

  Future<void> _loadMore({bool reset = false}) async {
    if (_isLoadingMore) return;
    setState(() {
      _isLoadingMore = true;
      if (reset) _errorText = null;
    });

    try {
      final page = await HistoryService.instance.fetchPage(
        filter: _filter,
        limit: _pageSize,
        cursor: reset ? null : _cursor,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _events
            ..clear()
            ..addAll(page.events);
        } else {
          _events.addAll(page.events);
        }
        _cursor = page.lastSnapshot;
        _hasMore = page.hasMore;
        _errorText = null;
      });
    } on FirebaseException catch (error) {
      if (!mounted) return;
      setState(() {
        _errorText = error.message ?? 'Could not load history.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorText = 'Could not load history.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingInitial = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _openFilters() async {
    final next = await showHistoryFiltersSheet(
      context: context,
      current: _filter,
      defaults: AppSettingsStore.instance.settings.defaultHistoryFilter,
    );
    if (next == null || !mounted) return;
    final noChange =
        next.category == _filter.category &&
        next.from == _filter.from &&
        next.to == _filter.to &&
        next.normalizedSearchQuery == _filter.normalizedSearchQuery;
    if (noChange) return;
    setState(() {
      _filter = next.copyWith(searchQuery: _filter.searchQuery);
    });
    await _loadInitial();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final next = _filter.copyWith(searchQuery: value);
      if (next.normalizedSearchQuery == _filter.normalizedSearchQuery) return;
      setState(() {
        _filter = next;
      });
      _loadInitial();
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    if (_searchController.text.isEmpty &&
        _filter.normalizedSearchQuery.isEmpty) {
      return;
    }
    _searchController.clear();
    setState(() {
      _filter = _filter.copyWith(clearSearch: true);
    });
    _loadInitial();
  }

  String _filterSummary() {
    final category = _filter.category == HistoryCategoryFilter.all
        ? 'All categories'
        : _filter.category.label;
    final localizations = MaterialLocalizations.of(context);
    String formatDt(DateTime? value) {
      if (value == null) return 'Any';
      final date = localizations.formatCompactDate(value);
      final time = localizations.formatTimeOfDay(
        TimeOfDay.fromDateTime(value),
        alwaysUse24HourFormat: true,
      );
      return '$date $time';
    }

    return '$category • ${formatDt(_filter.from)} → ${formatDt(_filter.to)}';
  }

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: TextField(
        key: const Key('history_search_field'),
        controller: _searchController,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search history',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _filter.normalizedSearchQuery.isEmpty
              ? null
              : IconButton(
                  key: const Key('history_search_clear_button'),
                  tooltip: 'Clear search',
                  onPressed: _clearSearch,
                  icon: const Icon(Icons.clear),
                ),
          border: const OutlineInputBorder(),
        ),
        onChanged: _onSearchChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppScaffold(
      title: 'History',
      currentRoute: AppRoutes.history,
      body: SafeArea(
        child: Column(
          children: [
            AppFilterRow(summary: _filterSummary(), onPressed: _openFilters),
            _buildSearchField(),
            if (_isLoadingInitial)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_errorText != null)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      _errorText!,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              )
            else if (_events.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    _filter.isDefault
                        ? 'No history events yet.'
                        : 'No history events match your filters.',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 16),
                  itemCount: _events.length + (_isLoadingMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= _events.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final event = _events[index];
                    return _HistoryEventCard(event: event);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HistoryEventCard extends StatelessWidget {
  const _HistoryEventCard({required this.event});

  final HistoryEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = switch (event.category) {
      HistoryEventCategory.tasks => Icons.task_alt_rounded,
      HistoryEventCategory.goldShop => Icons.monetization_on_outlined,
      HistoryEventCategory.avatar => Icons.face_6_outlined,
      HistoryEventCategory.userSettings => Icons.manage_accounts_outlined,
    };

    final chipColor = switch (event.category) {
      HistoryEventCategory.tasks => theme.colorScheme.primaryContainer,
      HistoryEventCategory.goldShop => theme.colorScheme.tertiaryContainer,
      HistoryEventCategory.avatar => theme.colorScheme.secondaryContainer,
      HistoryEventCategory.userSettings => theme.colorScheme.secondaryContainer,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: chipColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        event.description,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _orderedCategories(event.categories)
                        .map(
                          (category) => Chip(
                            label: Text(category.label),
                            visualDensity: VisualDensity.compact,
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _formatDateTime(context, event.createdAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDateTime(BuildContext context, DateTime dateTime) {
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatCompactDate(dateTime);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(dateTime),
      alwaysUse24HourFormat: true,
    );
    return '$date • $time';
  }

  static List<HistoryEventCategory> _orderedCategories(
    Set<HistoryEventCategory> categories,
  ) {
    const order = <HistoryEventCategory>[
      HistoryEventCategory.tasks,
      HistoryEventCategory.goldShop,
      HistoryEventCategory.avatar,
      HistoryEventCategory.userSettings,
    ];
    return order.where(categories.contains).toList(growable: false);
  }
}
