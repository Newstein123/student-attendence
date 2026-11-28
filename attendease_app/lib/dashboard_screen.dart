// Flutter 3.47+ marks this import deprecated (in favour of the separate
// material_ui package); we keep it so the app also builds on older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'api_config.dart';
import 'api_service.dart';
import 'status_style.dart';
import 'widgets.dart';

/// Tab 1: today's numbers + a 7-day bar chart.
/// Uses GET /dashboard/stats and GET /dashboard/trend.
class DashboardScreen extends StatefulWidget {
  final int refreshSignal;

  const DashboardScreen({super.key, this.refreshSignal = 0});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DateTime _selectedDate = today();
  Map<String, dynamic>? _stats;
  List<dynamic> _trend = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The tab was selected again in the NavigationBar -> refresh.
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadData();
    }
  }

  // Only the newest request may update the screen (an older, slower
  // response must not overwrite newer filters).
  int _requestId = 0;

  Future<void> _loadData() async {
    final int requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final String date = formatDate(_selectedDate);
      // Run both requests at the same time.
      final List<dynamic> results = await Future.wait<dynamic>([
        ApiService.get('/dashboard/stats', query: {'date': date}),
        ApiService.get('/dashboard/trend',
            query: {'days': '7', 'end_date': date}),
      ]);

      if (!mounted || requestId != _requestId) return;
      setState(() {
        _stats = Map<String, dynamic>.from(results[0] as Map);
        _trend = List<dynamic>.from(results[1] as List);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _isLoading = false;
        _error = errorMessage(e);
      });
      if (isUnauthorized(e)) handleApiError(context, e);
    }
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: today(),
      helpText: 'Show stats for',
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedDate = picked);
    _loadData();
  }

  String _greeting() {
    final int hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _stats == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return RefreshIndicator(
        onRefresh: _loadData,
        child: ScrollableMessage(
          child: ErrorState(message: _error!, onRetry: _loadData),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (_isLoading) const LinearProgressIndicator(),
          _buildGreeting(context),
          const SizedBox(height: 16),
          _buildDateSelector(context),
          const SizedBox(height: 12),
          if (toInt(_stats!['total_students']) == 0)
            const Card(
              child: EmptyState(
                icon: Icons.group_add_outlined,
                message: 'No students yet',
                subtitle: 'Add students in the Students tab to start '
                    'taking attendance.',
              ),
            )
          else ...[
            _buildStatGrid(),
            const SizedBox(height: 12),
            _buildRateCard(context),
          ],
          const SizedBox(height: 12),
          _buildTrendCard(context),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------

  Widget _buildGreeting(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String name = ApiConfig.teacher?['name']?.toString() ?? 'Teacher';
    final DateTime now = DateTime.now();

    return Card(
      color: colors.primaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_greeting()},',
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    name,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${weekdayName(now)}, ${displayDateTime(now)}',
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                ],
              ),
            ),
            Icon(Icons.school_rounded,
                size: 48, color: colors.onPrimaryContainer),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSelector(BuildContext context) {
    final bool isToday = formatDate(_selectedDate) == formatDate(today());
    return Row(
      children: [
        Expanded(
          child: Text(
            'Overview',
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (!isToday)
          TextButton(
            onPressed: () {
              setState(() => _selectedDate = today());
              _loadData();
            },
            child: const Text('Today'),
          ),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.calendar_today, size: 18),
          label: Text(isToday ? 'Today' : displayDateTime(_selectedDate)),
        ),
      ],
    );
  }

  Widget _buildStatGrid() {
    final Map<String, dynamic> s = _stats!;
    final List<Widget> cards = [
      StatCard(
        title: 'Total Students',
        value: '${toInt(s['total_students'])}',
        icon: Icons.groups,
        color: Theme.of(context).colorScheme.primary,
      ),
      StatCard(
        title: 'Present',
        value: '${toInt(s['present'])}',
        icon: Icons.check_circle,
        color: presentColor,
      ),
      StatCard(
        title: 'Absent',
        value: '${toInt(s['absent'])}',
        icon: Icons.cancel,
        color: absentColor,
      ),
      StatCard(
        title: 'Late',
        value: '${toInt(s['late'])}',
        icon: Icons.schedule,
        color: lateColor,
      ),
      StatCard(
        title: 'Unmarked',
        value: '${toInt(s['unmarked'])}',
        icon: Icons.help_outline,
        color: unmarkedColor,
      ),
      StatCard(
        title: 'Classes',
        value: '${toInt(s['total_classes'])}',
        icon: Icons.class_outlined,
        color: Theme.of(context).colorScheme.tertiary,
      ),
    ];

    // 2 columns on phones, 3 on wider screens.
    return LayoutBuilder(
      builder: (context, constraints) {
        const double spacing = 12;
        final int columns = constraints.maxWidth > 600 ? 3 : 2;
        final double cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map((card) => SizedBox(width: cardWidth, child: card))
              .toList(),
        );
      },
    );
  }

  Widget _buildRateCard(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double rate = toDouble(_stats!['attendance_rate']);
    final int total = toInt(_stats!['total_students']);
    final int unmarked = toInt(_stats!['unmarked']);
    final int marked = total - unmarked;
    final Color rateColor = rate >= 80
        ? presentColor
        : (rate >= 60 ? lateColor : absentColor);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              height: 84,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: (rate / 100).clamp(0.0, 1.0).toDouble(),
                    strokeWidth: 8,
                    color: rateColor,
                    backgroundColor: colors.surfaceContainerHighest,
                  ),
                  Center(
                    child: Text(
                      '${rate.toStringAsFixed(1)}%',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Attendance Rate',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '(Present + Late) / Marked students',
                    style: TextStyle(
                        color: colors.onSurfaceVariant, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : marked / total,
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Marked $marked of $total students',
                    style: TextStyle(
                        color: colors.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Hand-made stacked bar chart (no chart package): each day is a column
  // whose height is proportional to the number of records that day.
  // ---------------------------------------------------------------------------

  Widget _buildTrendCard(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;

    int maxTotal = 0;
    for (final dynamic day in _trend) {
      final int total =
          toInt(day['present']) + toInt(day['absent']) + toInt(day['late']);
      if (total > maxTotal) maxTotal = total;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Last 7 days',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Up to ${displayDateTime(_selectedDate)}',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (_trend.isEmpty || maxTotal == 0)
              const EmptyState(
                icon: Icons.bar_chart,
                message: 'No attendance recorded in this period',
              )
            else
              SizedBox(
                height: 200,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _trend
                      .map((day) => Expanded(
                            child: _buildBar(
                              context,
                              Map<String, dynamic>.from(day as Map),
                              maxTotal,
                            ),
                          ))
                      .toList(),
                ),
              ),
            const SizedBox(height: 12),
            const Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _LegendItem(color: presentColor, label: 'Present'),
                _LegendItem(color: lateColor, label: 'Late'),
                _LegendItem(color: absentColor, label: 'Absent'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBar(
      BuildContext context, Map<String, dynamic> day, int maxTotal) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final int present = toInt(day['present']);
    final int absent = toInt(day['absent']);
    final int lateCount = toInt(day['late']);
    final int total = present + absent + lateCount;

    return Column(
      children: [
        Text(
          total == 0 ? '' : '$total',
          style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: total == 0
                ? Container(
                    width: 20,
                    height: 3,
                    color: colors.outlineVariant,
                  )
                : FractionallySizedBox(
                    heightFactor: total / maxTotal,
                    widthFactor: 0.6,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(6)),
                      child: Column(
                        // top -> bottom: absent, late, present
                        children: [
                          if (absent > 0)
                            Expanded(
                                flex: absent,
                                child: Container(color: absentColor)),
                          if (lateCount > 0)
                            Expanded(
                                flex: lateCount,
                                child: Container(color: lateColor)),
                          if (present > 0)
                            Expanded(
                                flex: present,
                                child: Container(color: presentColor)),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          shortDate(day['date']?.toString() ?? ''),
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
