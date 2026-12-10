import 'package:material_ui/material_ui.dart';

import '../models/notice.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/category_style.dart';
import '../utils/date_time_utils.dart';
import '../utils/notice_filters.dart';
import '../widgets/empty_state.dart';
import '../widgets/notice_card.dart';
import 'home_shell.dart';
import 'notice_detail_screen.dart';

/// 首页三视图：临期 / 时间线 / 全部（见 `项目计划.md`「日常使用」）。
class NoticeHomeScreen extends StatefulWidget {
  const NoticeHomeScreen({super.key});

  @override
  State<NoticeHomeScreen> createState() => _NoticeHomeScreenState();
}

class _NoticeHomeScreenState extends State<NoticeHomeScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final state = AppScope.read(context);
    await state.refreshNotices();
    if (!mounted) return;
    showStateError(context, state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('通知'),
        actions: <Widget>[
          IconButton(
            tooltip: '刷新',
            onPressed: state.loadingNotices ? null : _refresh,
            icon: state.loadingNotices
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorSize: TabBarIndicatorSize.label,
          labelColor: theme.colorScheme.primary,
          unselectedLabelColor: const Color(0xFF6B7280),
          indicatorColor: theme.colorScheme.primary,
          tabs: const <Tab>[
            Tab(text: '临期'),
            Tab(text: '时间线'),
            Tab(text: '全部'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const <Widget>[_UpcomingTab(), _TimelineTab(), _AllTab()],
      ),
    );
  }
}

/// 临期视图：7 天内截止 / 开始的通知，按时间升序。
class _UpcomingTab extends StatelessWidget {
  const _UpcomingTab();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.loadingNotices && state.notices.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final items = NoticeFilters.upcoming(state.notices);
    return RefreshIndicator(
      onRefresh: state.refreshNotices,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          _UpcomingHeader(count: items.length),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 48),
              child: EmptyState(
                icon: Icons.event_available_outlined,
                title: '近 7 天没有临期通知',
                message: '新通知解析入库后会自动出现在这里，\n也可以在「全部」里浏览历史通知。',
              ),
            )
          else
            ...items.map(
              (notice) => NoticeCard(
                notice: notice,
                onTap: () => openNoticeDetail(context, notice),
              ),
            ),
        ],
      ),
    );
  }
}

class _UpcomingHeader extends StatelessWidget {
  const _UpcomingHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Row(
        children: <Widget>[
          Icon(Icons.hourglass_bottom, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Text(
            '未来 7 天 · $count 条',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text('按开始时间排序', style: captionStyleOf(context)),
        ],
      ),
    );
  }
}

/// 时间线视图：按月、按天分组展示。
class _TimelineTab extends StatefulWidget {
  const _TimelineTab();

  @override
  State<_TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends State<_TimelineTab> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _changeMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  void _backToToday() {
    final now = DateTime.now();
    setState(() => _month = DateTime(now.year, now.month));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.loadingNotices && state.notices.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final monthNotices = NoticeFilters.inMonth(state.notices, _month);
    final grouped = NoticeFilters.groupByDay(monthNotices);
    final now = DateTime.now();
    final isCurrentMonth = _month.year == now.year && _month.month == now.month;

    return Column(
      children: <Widget>[
        _MonthSwitcher(
          month: _month,
          count: monthNotices.length,
          showTodayAction: !isCurrentMonth,
          onPrevious: () => _changeMonth(-1),
          onNext: () => _changeMonth(1),
          onToday: _backToToday,
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refreshNotices,
            child: grouped.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const <Widget>[
                      Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: EmptyState(
                          icon: Icons.calendar_month_outlined,
                          title: '本月暂无通知',
                          message: '切换月份查看其他时间的通知。',
                        ),
                      ),
                    ],
                  )
                : ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: <Widget>[
                      for (final entry in grouped.entries) ...<Widget>[
                        _DayHeader(date: entry.key, count: entry.value.length),
                        for (final notice in entry.value)
                          NoticeCard(
                            notice: notice,
                            onTap: () => openNoticeDetail(context, notice),
                          ),
                      ],
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.month,
    required this.count,
    required this.showTodayAction,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime month;
  final int count;
  final bool showTodayAction;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 6),
      child: Row(
        children: <Widget>[
          IconButton(onPressed: onPrevious, tooltip: '上个月', icon: const Icon(Icons.chevron_left)),
          Text(
            formatYearMonth(month),
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 8),
          Text('$count 条', style: captionStyleOf(context)),
          const Spacer(),
          if (showTodayAction)
            TextButton(onPressed: onToday, child: const Text('回到本月'))
          else
            const SizedBox(width: 8),
          IconButton(onPressed: onNext, tooltip: '下个月', icon: const Icon(Icons.chevron_right)),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.date, required this.count});

  final DateTime date;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isToday = isSameDay(date, DateTime.now());
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
      child: Row(
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isToday ? theme.colorScheme.primary : const Color(0xFFBFC5D2),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${formatMonthDay(date)} · ${formatWeekday(date)}',
            style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          if (isToday) ...<Widget>[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '今天',
                style: TextStyle(fontSize: 11, color: theme.colorScheme.primary),
              ),
            ),
          ],
          const Spacer(),
          Text('$count 条', style: captionStyleOf(context)),
        ],
      ),
    );
  }
}

/// 全部视图：关键词 + 分类 + 状态筛选。
class _AllTab extends StatefulWidget {
  const _AllTab();

  @override
  State<_AllTab> createState() => _AllTabState();
}

class _AllTabState extends State<_AllTab> {
  final TextEditingController _searchController = TextEditingController();
  String _keyword = '';
  String _category = '';
  String _status = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final results = NoticeFilters.search(
      state.notices,
      keyword: _keyword,
      category: _category,
      status: _status,
    );
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: '搜索标题、内容、地点、发布人',
              prefixIcon: const Icon(Icons.search, size: 20),
              isDense: true,
              suffixIcon: _keyword.isEmpty
                  ? null
                  : IconButton(
                      tooltip: '清空',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _keyword = '');
                      },
                    ),
            ),
            onChanged: (value) => setState(() => _keyword = value),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: <Widget>[
              _FilterChip(
                label: '全部分类',
                selected: _category.isEmpty,
                onSelected: () => setState(() => _category = ''),
              ),
              for (final category in CategoryStyle.all)
                _FilterChip(
                  label: category,
                  selected: _category == category,
                  onSelected: () => setState(() => _category = _category == category ? '' : category),
                ),
            ],
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: <Widget>[
              _StatusChip(label: '全部状态', value: '', current: _status, onChanged: _applyStatus),
              _StatusChip(label: '已发布', value: Notice.statusPublished, current: _status, onChanged: _applyStatus),
              _StatusChip(label: '待确认', value: Notice.statusPending, current: _status, onChanged: _applyStatus),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refreshNotices,
            child: results.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const <Widget>[
                      Padding(
                        padding: EdgeInsets.only(top: 40),
                        child: EmptyState(
                          icon: Icons.filter_alt_off_outlined,
                          title: '没有匹配的通知',
                          message: '换一个关键词或分类试试。',
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(top: 4, bottom: 24),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final notice = results[index];
                      return NoticeCard(
                        notice: notice,
                        onTap: () => openNoticeDetail(context, notice),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  void _applyStatus(String value) => setState(() => _status = value);
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onSelected});

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label, style: const TextStyle(fontSize: 12.5)),
        selected: selected,
        onSelected: (_) => onSelected(),
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.value,
    required this.current,
    required this.onChanged,
  });

  final String label;
  final String value;
  final String current;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final selected = current == value;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 12.5, color: selected ? theme.colorScheme.primary : null)),
        selected: selected,
        onSelected: (_) => onChanged(value),
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
