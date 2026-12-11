import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/app_strings.dart';

class CompactButtonStyles {
  static const double controlHeight = 35.0;
  static const double searchHeight = 36.0;

  static ThemeData applyCompactTheme(ThemeData base, Color primary) {
    final borderRadius = BorderRadius.circular(9);
    const padding = EdgeInsets.symmetric(horizontal: 11, vertical: 0);
    const labelStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700);

    return base.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          maximumSize: const Size.fromHeight(36),
          padding: padding,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: labelStyle,
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, controlHeight),
          maximumSize: const Size.fromHeight(36),
          padding: padding,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: labelStyle,
          side: const BorderSide(color: Colors.black26),
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 34),
          maximumSize: const Size.fromHeight(36),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 0),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: labelStyle,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(controlHeight, controlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(6),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, controlHeight)),
          maximumSize: const WidgetStatePropertyAll(Size.fromHeight(36)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 9, vertical: 0),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: borderRadius),
          ),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: const Color(0xFFF1F5F9),
        labelPadding: const EdgeInsets.symmetric(horizontal: 5),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        labelStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: Color(0xFF0F172A),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ButtonStyle filled(Color bg, {Color fg = Colors.white}) =>
      FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(0, controlHeight),
        maximumSize: const Size.fromHeight(36),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  static ButtonStyle filledTonal(Color primary) => FilledButton.styleFrom(
        backgroundColor: primary.withValues(alpha: 0.14),
        foregroundColor: primary,
        minimumSize: const Size(0, controlHeight),
        maximumSize: const Size.fromHeight(36),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  static ButtonStyle outlined({Color? fg, Color? borderColor}) =>
      OutlinedButton.styleFrom(
        foregroundColor: fg,
        minimumSize: const Size(0, controlHeight),
        maximumSize: const Size.fromHeight(36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        side: BorderSide(color: borderColor ?? Colors.black26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  static ButtonStyle iconBox({Color? bg, Color? fg, Color? borderColor}) =>
      IconButton.styleFrom(
        backgroundColor: bg ?? Colors.white,
        foregroundColor: fg,
        minimumSize: const Size(controlHeight, controlHeight),
        maximumSize: const Size(controlHeight, controlHeight),
        fixedSize: const Size(controlHeight, controlHeight),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        side: BorderSide(color: borderColor ?? Colors.black26),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      );

  static Widget singleLineLabel(String text, {TextStyle? style}) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: style,
      );
}

class CompactExportEntry<T> {
  final T value;
  final IconData icon;
  final String label;
  final Color? color;

  const CompactExportEntry({
    required this.value,
    required this.icon,
    required this.label,
    this.color,
  });
}

class CompactExportMenu<T> extends StatelessWidget {
  final List<CompactExportEntry<T>> items;
  final ValueChanged<T> onSelected;
  final String label;
  final String tooltip;
  final Color primaryColor;
  final IconData icon;
  final bool showLabelOnCompact;

  const CompactExportMenu({
    super.key,
    required this.items,
    required this.onSelected,
    required this.label,
    required this.tooltip,
    required this.primaryColor,
    this.icon = Icons.download_rounded,
    this.showLabelOnCompact = true,
  });

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 390;
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final item in items)
          PopupMenuItem<T>(
            value: item.value,
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: 17, color: item.color ?? primaryColor),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: item.color,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        height: CompactButtonStyles.controlHeight,
        padding: EdgeInsets.symmetric(
          horizontal: (!showLabelOnCompact || narrow) ? 8 : 10,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.black26),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: primaryColor),
            if (showLabelOnCompact && !narrow) ...[
              const SizedBox(width: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: primaryColor,
                ),
              ),
            ],
            const SizedBox(width: 2),
            Icon(Icons.arrow_drop_down_rounded, size: 17, color: primaryColor),
          ],
        ),
      ),
    );
  }
}

class CompactSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;
  final bool hasText;

  const CompactSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onChanged,
    this.onClear,
    this.hasText = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: CompactButtonStyles.searchHeight,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 12.5),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          prefixIcon: const Icon(Icons.search, size: 17),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 34, minHeight: 34),
          suffixIcon: hasText
              ? IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 30, minHeight: 30),
                  icon: const Icon(Icons.close, size: 15),
                  onPressed: onClear,
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: Colors.black12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 1.3,
            ),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
          ),
        ),
      ),
    );
  }
}

class CompactDropdownBox<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final Color? accentColor;
  final double? maxWidth;
  final bool isExpanded;

  const CompactDropdownBox({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.accentColor,
    this.maxWidth,
    this.isExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: CompactButtonStyles.controlHeight,
        maxHeight: CompactButtonStyles.controlHeight,
        maxWidth: maxWidth ?? double.infinity,
      ),
      child: Container(
        height: CompactButtonStyles.controlHeight,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.black26),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            isExpanded: isExpanded,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: accentColor ?? Colors.grey.shade700,
            ),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class CompactFilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final IconData? icon;

  const CompactFilterChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? color : Colors.black12,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? Colors.white : color,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CompactHeaderBar extends StatelessWidget {
  final Widget? line1Left;
  final List<Widget> line1Trailing;
  final Widget? searchField;
  final Widget? line2Trailing;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;

  const CompactHeaderBar({
    super.key,
    this.line1Left,
    this.line1Trailing = const [],
    this.searchField,
    this.line2Trailing,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 8),
    this.backgroundColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    final hasLine1 = line1Left != null || line1Trailing.isNotEmpty;
    final hasLine2 = searchField != null || line2Trailing != null;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: backgroundColor,
        border: const Border(
          bottom: BorderSide(color: Color(0x14000000), width: 1),
        ),
      ),
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasLine1)
            SizedBox(
              height: 36,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (line1Left != null)
                    Expanded(child: line1Left!)
                  else
                    const Spacer(),
                  for (int i = 0; i < line1Trailing.length; i++) ...[
                    const SizedBox(width: 6),
                    line1Trailing[i],
                  ],
                ],
              ),
            ),
          if (hasLine1 && hasLine2) const SizedBox(height: 6),
          if (hasLine2)
            SizedBox(
              height: 36,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (searchField != null) Expanded(child: searchField!),
                  if (searchField != null && line2Trailing != null)
                    const SizedBox(width: 6),
                  if (line2Trailing != null)
                    searchField == null
                        ? Expanded(child: line2Trailing!)
                        : Flexible(
                            flex: 0,
                            child: line2Trailing!,
                          ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

enum DateFilterPreset {
  today,
  yesterday,
  thisMonth,
  lastMonth,
  custom,
  all,
}

class DateFilterSelection {
  final DateFilterPreset preset;
  final DateTime? customStart;
  final DateTime? customEnd;

  const DateFilterSelection({
    this.preset = DateFilterPreset.today,
    this.customStart,
    this.customEnd,
  });

  static const DateFilterSelection today =
      DateFilterSelection(preset: DateFilterPreset.today);
  static const DateFilterSelection yesterday =
      DateFilterSelection(preset: DateFilterPreset.yesterday);
  static const DateFilterSelection thisMonth =
      DateFilterSelection(preset: DateFilterPreset.thisMonth);
  static const DateFilterSelection all =
      DateFilterSelection(preset: DateFilterPreset.all);

  bool get isToday => preset == DateFilterPreset.today;
  bool get isAll => preset == DateFilterPreset.all;

  (DateTime?, DateTime?) resolveBounds({DateTime? reference}) {
    final now = reference ?? DateTime.now();
    switch (preset) {
      case DateFilterPreset.today:
        final s = DateTime(now.year, now.month, now.day);
        final e = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
        return (s, e);
      case DateFilterPreset.yesterday:
        final y = DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 1));
        final e = DateTime(y.year, y.month, y.day, 23, 59, 59, 999);
        return (y, e);
      case DateFilterPreset.thisMonth:
        final s = DateTime(now.year, now.month, 1);
        final e = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
        return (s, e);
      case DateFilterPreset.lastMonth:
        final s = DateTime(now.year, now.month - 1, 1);
        final lastDay = DateTime(now.year, now.month, 0);
        final e =
            DateTime(lastDay.year, lastDay.month, lastDay.day, 23, 59, 59, 999);
        return (s, e);
      case DateFilterPreset.custom:
        if (customStart == null && customEnd == null) return (null, null);
        final start = customStart ?? customEnd!;
        final end = customEnd ?? customStart!;
        final orderedStart = start.isAfter(end) ? end : start;
        final orderedEnd = start.isAfter(end) ? start : end;
        final s =
            DateTime(orderedStart.year, orderedStart.month, orderedStart.day);
        final e = DateTime(orderedEnd.year, orderedEnd.month, orderedEnd.day,
            23, 59, 59, 999);
        return (s, e);
      case DateFilterPreset.all:
        return (null, null);
    }
  }

  bool matches(DateTime dt, {DateTime? reference}) {
    final (start, end) = resolveBounds(reference: reference);
    if (start != null && dt.isBefore(start)) return false;
    if (end != null && dt.isAfter(end)) return false;
    return true;
  }

  String label(AppStrings s) {
    switch (preset) {
      case DateFilterPreset.today:
        return s.t('date_today');
      case DateFilterPreset.yesterday:
        return s.t('date_yesterday');
      case DateFilterPreset.thisMonth:
        return s.t('date_this_month');
      case DateFilterPreset.lastMonth:
        return s.t('date_last_month');
      case DateFilterPreset.custom:
        if (customStart != null && customEnd != null) {
          final df = DateFormat('dd MMM');
          if (customStart!.year == customEnd!.year &&
              customStart!.month == customEnd!.month &&
              customStart!.day == customEnd!.day) {
            return DateFormat('dd MMM yy').format(customStart!);
          }
          return '${df.format(customStart!)}–${df.format(customEnd!)}';
        }
        return s.t('date_custom_range');
      case DateFilterPreset.all:
        return s.t('date_all');
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DateFilterSelection &&
        other.preset == preset &&
        other.customStart == customStart &&
        other.customEnd == customEnd;
  }

  @override
  int get hashCode => Object.hash(preset, customStart, customEnd);
}

class CompactDateFilterButton extends StatelessWidget {
  final DateFilterSelection selection;
  final ValueChanged<DateFilterSelection> onChanged;
  final AppStrings s;
  final Color primaryColor;
  final double maxWidth;

  const CompactDateFilterButton({
    super.key,
    required this.selection,
    required this.onChanged,
    required this.s,
    required this.primaryColor,
    this.maxWidth = 148,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initialStart =
        selection.customStart ?? now.subtract(const Duration(days: 7));
    final initialEnd = selection.customEnd ?? now;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: DateTimeRange(
        start: initialStart.isAfter(initialEnd) ? initialEnd : initialStart,
        end: initialStart.isAfter(initialEnd) ? initialStart : initialEnd,
      ),
    );
    if (picked != null) {
      onChanged(DateFilterSelection(
        preset: DateFilterPreset.custom,
        customStart: picked.start,
        customEnd: picked.end,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeHighlight = !selection.isToday;
    final labelText = selection.label(s);
    return PopupMenuButton<DateFilterPreset>(
      tooltip: s.t('date_range'),
      onSelected: (preset) async {
        if (preset == DateFilterPreset.custom) {
          await _pickCustomRange(context);
          return;
        }
        onChanged(DateFilterSelection(preset: preset));
      },
      itemBuilder: (_) => [
        for (final entry in [
          (DateFilterPreset.today, s.t('date_today')),
          (DateFilterPreset.yesterday, s.t('date_yesterday')),
          (DateFilterPreset.thisMonth, s.t('date_this_month')),
          (DateFilterPreset.lastMonth, s.t('date_last_month')),
          (DateFilterPreset.custom, s.t('date_custom_range')),
          (DateFilterPreset.all, s.t('date_all')),
        ])
          PopupMenuItem<DateFilterPreset>(
            value: entry.$1,
            height: 38,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selection.preset == entry.$1
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 16,
                  color:
                      selection.preset == entry.$1 ? primaryColor : Colors.grey,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    entry.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: CompactButtonStyles.controlHeight,
          maxHeight: CompactButtonStyles.controlHeight,
          maxWidth: maxWidth,
        ),
        child: Container(
          height: CompactButtonStyles.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: activeHighlight
                ? primaryColor.withValues(alpha: 0.08)
                : Colors.white,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: activeHighlight ? primaryColor : Colors.black26,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.date_range_rounded,
                size: 15,
                color: activeHighlight ? primaryColor : Colors.grey.shade800,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  labelText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: activeHighlight
                        ? primaryColor
                        : const Color(0xFF1E293B),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 17,
                color: activeHighlight ? primaryColor : Colors.grey.shade700,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CompactDateEmptyHint extends StatelessWidget {
  final AppStrings s;
  final DateFilterSelection selection;
  final VoidCallback onShowAllDates;
  final Color primaryColor;

  const CompactDateEmptyHint({
    super.key,
    required this.s,
    required this.selection,
    required this.onShowAllDates,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    if (selection.isAll) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: OutlinedButton.icon(
        style: CompactButtonStyles.outlined(
          fg: primaryColor,
          borderColor: primaryColor.withValues(alpha: 0.45),
        ),
        onPressed: onShowAllDates,
        icon: const Icon(Icons.calendar_view_month_rounded, size: 15),
        label: CompactButtonStyles.singleLineLabel(s.t('show_all_dates')),
      ),
    );
  }
}
