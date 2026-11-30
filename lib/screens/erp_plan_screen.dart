import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../models/business_profile.dart';
import '../services/app_strings.dart';
import '../services/ui_helpers.dart';

class ErpPlanScreen extends StatefulWidget {
  final BusinessProfile profile;
  final AppStrings s;
  final bool embedded;

  const ErpPlanScreen({
    super.key,
    required this.profile,
    required this.s,
    this.embedded = false,
  });

  @override
  State<ErpPlanScreen> createState() => _ErpPlanScreenState();
}

class _ErpPlanScreenState extends State<ErpPlanScreen> {
  String _markdown = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPlan();
  }

  Future<void> _loadPlan() async {
    try {
      final text = await rootBundle
          .loadString('docs/ACCOUNTING_ERP_IMPLEMENTATION_PLAN.md');
      if (mounted) {
        setState(() {
          _markdown = text;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _markdown =
              'Unable to load docs/ACCOUNTING_ERP_IMPLEMENTATION_PLAN.md';
          _loading = false;
        });
      }
    }
  }

  List<Widget> _buildMarkdownBlocks(String md, Color primary) {
    final lines = md.split('\n');
    final widgets = <Widget>[];
    bool inCode = false;
    final codeLines = <String>[];

    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.startsWith('```')) {
        if (inCode) {
          widgets.add(
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                codeLines.join('\n'),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: Color(0xFFE2E8F0),
                  height: 1.35,
                ),
              ),
            ),
          );
          codeLines.clear();
          inCode = false;
        } else {
          inCode = true;
        }
        continue;
      }
      if (inCode) {
        codeLines.add(line);
        continue;
      }

      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
      } else if (line.trim() == '---') {
        widgets.add(const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1),
        ));
      } else if (line.startsWith('# ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Text(
            line.substring(2).trim(),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: primary,
              height: 1.25,
            ),
          ),
        ));
      } else if (line.startsWith('## ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 4),
          child: Text(
            line.substring(3).trim(),
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
        ));
      } else if (line.startsWith('### ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 3),
          child: Text(
            line.substring(4).trim(),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: primary,
            ),
          ),
        ));
      } else if (line.startsWith('#### ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Text(
            line.substring(5).trim(),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E293B),
            ),
          ),
        ));
      } else if (line.startsWith('> ')) {
        widgets.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: primary.withValues(alpha: 0.25)),
            ),
            child: Text(
              line.substring(2).replaceAll('**', '').trim(),
              style: const TextStyle(fontSize: 12.2, height: 1.4),
            ),
          ),
        );
      } else if (line.startsWith('|')) {
        final cells = line
            .split('|')
            .map((c) => c.trim().replaceAll('**', ''))
            .where((c) => c.isNotEmpty)
            .toList();
        if (cells.isEmpty ||
            cells.every((c) => RegExp(r'^[:\-]+$').hasMatch(c))) {
          continue;
        }
        widgets.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border(
                bottom: BorderSide(color: Colors.grey.shade200),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    cells.first,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 11.5),
                  ),
                ),
                for (int i = 1; i < cells.length; i++)
                  Expanded(
                    flex: i == 1 ? 3 : 2,
                    child: Text(
                      cells[i],
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
              ],
            ),
          ),
        );
      } else if (line.trimLeft().startsWith('- [x] ') ||
          line.trimLeft().startsWith('- [ ] ')) {
        final trimmed = line.trimLeft();
        final checked = trimmed.startsWith('- [x] ');
        final text = trimmed.substring(6).replaceAll('**', '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  checked
                      ? Icons.check_box_rounded
                      : Icons.check_box_outline_blank_rounded,
                  size: 16,
                  color: checked ? const Color(0xFF16A34A) : Colors.grey,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 12.2,
                      fontWeight: checked ? FontWeight.w700 : FontWeight.w500,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        final cleaned = line.replaceAll('**', '').replaceAll('`', '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Text(
              cleaned,
              style: const TextStyle(fontSize: 12.4, height: 1.42),
            ),
          ),
        );
      }
    }

    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);

    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              Container(
                color: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.description_outlined, color: primary, size: 18),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'docs/ACCOUNTING_ERP_IMPLEMENTATION_PLAN.md',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'monospace',
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _markdown));
                        if (context.mounted) {
                          UiHelpers.showFeedback(context, s.t('plan_copied'));
                        }
                      },
                      icon: const Icon(Icons.copy, size: 14),
                      label: Text(s.t('copy_plan_md'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        SharePlus.instance.share(
                          ShareParams(
                            text: _markdown,
                            title: 'ACCOUNTING_ERP_IMPLEMENTATION_PLAN.md',
                          ),
                        );
                      },
                      icon: const Icon(Icons.share, size: 14),
                      label: Text(s.t('share_plan_md'),
                          style: const TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: _buildMarkdownBlocks(_markdown, primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );

    if (widget.embedded) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: content,
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      appBar: AppBar(
        title: Text(s.t('erp_plan_title')),
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      body: content,
    );
  }
}
