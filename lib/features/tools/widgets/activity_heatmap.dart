import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class ActivityHeatmap extends StatelessWidget {
  final Map<DateTime, int> datasets;
  final DateTime? startDate;
  final DateTime? endDate;

  const ActivityHeatmap({
    super.key,
    required this.datasets,
    this.startDate,
    this.endDate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final end = endDate ?? DateTime.now();
    final start = startDate ?? end.subtract(const Duration(days: 364));

    final normalizedDatasets = <DateTime, int>{};
    datasets.forEach((key, value) {
      final normalizedKey = DateTime(key.year, key.month, key.day);
      normalizedDatasets[normalizedKey] =
          (normalizedDatasets[normalizedKey] ?? 0) + value;
    });

    final totalDays = end.difference(start).inDays + 1;
    final totalWeeks = (totalDays / 7).ceil();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.045),
          width: 0.5,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                CupertinoIcons.flame_fill,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Üretkenlik Haritası',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                'Az',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 4),
              _buildLegendBox(0, context),
              _buildLegendBox(2, context),
              _buildLegendBox(5, context),
              _buildLegendBox(9, context),
              const SizedBox(width: 4),
              Text(
                'Çok',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(totalWeeks, (weekIndex) {
                return Padding(
                  padding: const EdgeInsets.only(left: 3.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(7, (dayIndex) {
                      final dayOffset = (weekIndex * 7) + dayIndex;
                      final currentDate =
                          start.add(Duration(days: dayOffset));

                      if (currentDate.isAfter(end)) {
                        return const SizedBox(width: 10, height: 10);
                      }

                      final normalizedCurrent = DateTime(
                        currentDate.year,
                        currentDate.month,
                        currentDate.day,
                      );
                      final count =
                          normalizedDatasets[normalizedCurrent] ?? 0;

                      return Tooltip(
                        message: '$count katkı\n${_formatDate(currentDate)}',
                        child: Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(bottom: 3.0),
                          decoration: BoxDecoration(
                            color: _getColorForCount(count, theme),
                            borderRadius: BorderRadius.circular(2.5),
                          ),
                        ),
                      );
                    }),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendBox(int level, BuildContext context) {
    return Container(
      width: 9,
      height: 9,
      margin: const EdgeInsets.symmetric(horizontal: 1.5),
      decoration: BoxDecoration(
        color: _getColorForCount(level, Theme.of(context)),
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
  }

  Color _getColorForCount(int count, ThemeData theme) {
    final baseColor = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final emptyColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.05);

    if (count == 0) return emptyColor;
    if (count <= 2) return baseColor.withValues(alpha: 0.25);
    if (count <= 4) return baseColor.withValues(alpha: 0.45);
    if (count <= 6) return baseColor.withValues(alpha: 0.70);
    return baseColor;
  }

  String _formatDate(DateTime date) {
    const months = [
      'Oca',
      'Şub',
      'Mar',
      'Nis',
      'May',
      'Haz',
      'Tem',
      'Ağu',
      'Eyl',
      'Eki',
      'Kas',
      'Ara',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}
