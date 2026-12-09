import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/business_profile.dart';
import '../models/enterprise_models.dart';
import '../services/app_strings.dart';
import '../services/excel_export_service.dart';
import '../services/file_export_bridge.dart';
import '../services/firestore_service.dart';
import '../services/pdf_document_service.dart';
import '../services/ui_helpers.dart';
import '../services/whatsapp_service.dart';
import '../widgets/compact_ui.dart';

class GovernanceSecurityScreen extends StatefulWidget {
  final FirestoreService service;
  final BusinessProfile profile;
  final AppStrings s;
  final String currentRole;
  final bool embedded;

  const GovernanceSecurityScreen({
    super.key,
    required this.service,
    required this.profile,
    required this.s,
    this.currentRole = 'owner',
    this.embedded = false,
  });

  @override
  State<GovernanceSecurityScreen> createState() =>
      _GovernanceSecurityScreenState();
}

class _GovernanceSecurityScreenState extends State<GovernanceSecurityScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final TextEditingController _auditSearchCtrl = TextEditingController();
  DateFilterSelection _auditDateFilter = DateFilterSelection.today;
  late TextEditingController _lockMonthCtrl;
  late bool _blockOverCreditLimit;
  bool _savingPolicy = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _lockMonthCtrl = TextEditingController(text: widget.profile.lockedPeriodMonth);
    _blockOverCreditLimit = widget.profile.blockCreditLimitExceeded;
  }

  @override
  void didUpdateWidget(covariant GovernanceSecurityScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.lockedPeriodMonth != widget.profile.lockedPeriodMonth) {
      _lockMonthCtrl.text = widget.profile.lockedPeriodMonth;
    }
    if (oldWidget.profile.blockCreditLimitExceeded !=
        widget.profile.blockCreditLimitExceeded) {
      _blockOverCreditLimit = widget.profile.blockCreditLimitExceeded;
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _auditSearchCtrl.dispose();
    _lockMonthCtrl.dispose();
    super.dispose();
  }

  String _roleLabel(String role) {
    final s = widget.s;
    switch (role) {
      case 'owner':
        return s.t('role_owner');
      case 'accountant':
        return s.t('role_accountant');
      case 'warehouse':
        return s.t('role_warehouse');
      default:
        return s.t('role_sales');
    }
  }

  Future<void> _sendResetEmail(String email) async {
    final s = widget.s;
    final res = await widget.service.sendStaffPasswordResetEmail(email);
    if (!mounted) return;
    if (res == 'sent') {
      UiHelpers.showFeedback(context, '${s.t('reset_password_sent')} $email');
    } else {
      final errDetail = res.startsWith('error:')
          ? res.replaceFirst('error:', '')
          : s.t('reset_password_failed');
      UiHelpers.showFeedback(context, errDetail, isError: true);
    }
  }

  Future<void> _openStaffInviteDialog(
    [StaffRoleAccess? roleItem, String? tempPassword]
  ) async {
    final s = widget.s;
    final appOrigin = Uri.base.scheme.startsWith('http')
        ? Uri.base.origin
        : 'https://order-desk-wapp.web.app';
    final emailText = roleItem?.email ?? '<staff-email@company.com>';
    final roleName =
        roleItem != null ? _roleLabel(roleItem.role) : s.t('role_sales');
    final cleanPass = (tempPassword ?? '').trim();
    final inviteLines = <String>[
      '${widget.profile.brandName} — OrderDesk ERP Staff Access',
      'App Link: $appOrigin',
      'Login Email: $emailText',
      'Assigned Role: $roleName',
      if (cleanPass.isNotEmpty) 'Temporary Password: $cleanPass',
      if (cleanPass.isEmpty)
        'Sign in with your password (or use Forgot Password / Activate Login on the sign-in screen).',
    ];
    final inviteMessage = inviteLines.join('\n');
    final phoneCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text(s.t('staff_invite_guide_title')),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.t('staff_invite_summary'),
                  style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Colors.grey.shade800),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: SelectableText(
                    inviteMessage,
                    style: const TextStyle(fontSize: 12, height: 1.38),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: s.t('staff_phone_optional'),
                    prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: Text(s.t('close')),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: inviteMessage));
              if (dCtx.mounted) Navigator.pop(dCtx);
              if (mounted) {
                UiHelpers.showFeedback(context, s.t('copy_invite_msg'));
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: Text(s.t('copy_invite_msg')),
          ),
          FilledButton.icon(
            onPressed: () async {
              final ok = await WhatsAppService.openDirectChat(
                phone: phoneCtrl.text.trim(),
                message: inviteMessage,
                logMeta: WhatsAppLogMeta(
                  recipientName: roleItem?.name ?? emailText,
                  stage: 'staff_invite',
                  lang: s.lang,
                ),
                logWhenEmptyPhone: true,
              );
              if (dCtx.mounted) Navigator.pop(dCtx);
              if (!ok && mounted) {
                await Clipboard.setData(ClipboardData(text: inviteMessage));
                if (mounted) {
                  UiHelpers.showFeedback(context, s.t('copy_invite_msg'));
                }
              }
            },
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(s.t('send_whatsapp_invite')),
          ),
        ],
      ),
    );
    phoneCtrl.dispose();
  }

  Future<void> _openRoleDialog({StaffRoleAccess? existing}) async {
    final s = widget.s;
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final passCtrl = TextEditingController();
    String role = existing?.role ?? 'sales';
    bool active = existing?.active ?? true;
    bool obscurePass = true;
    bool saving = false;

    StaffRoleAccess? savedRoleForInvite;
    String? createdPasswordForInvite;

    await showDialog(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDlg) => AlertDialog(
          title: Text(s.t('add_staff_role')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: emailCtrl,
                  enabled: existing == null,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: s.t('staff_email'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('staff_name'),
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: s.t('current_role_label'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  items: StaffRoleAccess.roles
                      .map((r) =>
                          DropdownMenuItem(value: r, child: Text(_roleLabel(r))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => role = v);
                  },
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.t('active_staff')),
                  value: active,
                  onChanged: (v) => setDlg(() => active = v),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: passCtrl,
                  obscureText: obscurePass,
                  decoration: InputDecoration(
                    labelText: s.t('staff_password_optional_label'),
                    helperText: s.t('staff_password_optional_hint'),
                    helperMaxLines: 2,
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setDlg(() => obscurePass = !obscurePass),
                    ),
                  ),
                ),
                if (existing != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () => _sendResetEmail(existing.email),
                    icon: const Icon(Icons.lock_reset_outlined, size: 17),
                    label: Text(s.t('reset_password_email')),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dCtx),
              child: Text(s.t('cancel')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final cleanEmail = emailCtrl.text.trim().toLowerCase();
                      final rawPass = passCtrl.text.trim();
                      if (!cleanEmail.contains('@')) {
                        UiHelpers.showFeedback(dCtx, s.t('fill_required_fields'),
                            isError: true);
                        return;
                      }
                      if (rawPass.isNotEmpty && rawPass.length < 6) {
                        UiHelpers.showFeedback(
                          dCtx,
                          '${s.t('password')}: min 6 chars',
                          isError: true,
                        );
                        return;
                      }
                      setDlg(() => saving = true);
                      try {
                        final roleRecord = StaffRoleAccess(
                          id: StaffRoleAccess.normalizeEmailId(cleanEmail),
                          email: cleanEmail,
                          name: nameCtrl.text.trim(),
                          role: role,
                          active: active,
                          updatedAt: DateTime.now(),
                        );
                        await widget.service.saveStaffRole(roleRecord);

                        String feedbackMsg = s.t('saved');
                        bool isErrFeedback = false;

                        if (rawPass.isNotEmpty) {
                          final authStatus =
                              await widget.service.createStaffAuthLogin(
                            email: cleanEmail,
                            password: rawPass,
                          );
                          if (authStatus == 'created') {
                            feedbackMsg = s.t('staff_login_created');
                            savedRoleForInvite = roleRecord;
                            createdPasswordForInvite = rawPass;
                          } else if (authStatus == 'already_exists') {
                            feedbackMsg = s.t('staff_login_exists');
                          } else if (authStatus == 'email_auth_disabled') {
                            feedbackMsg = s.t('staff_login_auth_disabled');
                            isErrFeedback = true;
                          } else {
                            feedbackMsg = authStatus.replaceFirst('error:', '');
                            isErrFeedback = true;
                          }
                        }

                        if (dCtx.mounted) Navigator.pop(dCtx);
                        if (mounted) {
                          UiHelpers.showFeedback(
                            context,
                            feedbackMsg,
                            isError: isErrFeedback,
                          );
                        }
                      } catch (e) {
                        setDlg(() => saving = false);
                        if (mounted) {
                          final msg = e.toString().contains('cannot_remove_last_owner')
                              ? s.t('cannot_remove_last_owner')
                              : s.t('action_failed');
                          UiHelpers.showFeedback(context, msg, isError: true);
                        }
                      }
                    },
              child: Text(saving ? '...' : s.t('save')),
            ),
          ],
        ),
      ),
    );
    emailCtrl.dispose();
    nameCtrl.dispose();
    passCtrl.dispose();

    if (mounted &&
        savedRoleForInvite != null &&
        createdPasswordForInvite != null) {
      await _openStaffInviteDialog(
        savedRoleForInvite,
        createdPasswordForInvite,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final primary = Color(widget.profile.primaryColorHex);
    final isOwner = RolePermissionMatrix.canManageGovernance(widget.currentRole);
    final df = DateFormat('dd MMM yy HH:mm');

    final body = Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: Color(0x14000000), width: 1),
            ),
          ),
          child: SizedBox(
            height: 40,
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: primary,
              unselectedLabelColor: Colors.grey.shade700,
              indicatorColor: primary,
              labelPadding: const EdgeInsets.symmetric(horizontal: 12),
              labelStyle:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              tabs: [
                Tab(text: s.t('tab_team_roles')),
                Tab(text: s.t('tab_audit_log')),
                Tab(text: s.t('tab_period_credit_policy')),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // Tab 1: Team RBAC Roles
              StreamBuilder<List<StaffRoleAccess>>(
                stream: widget.service.watchStaffRoles(),
                builder: (context, snap) {
                  final roles = snap.data ?? [];
                  return ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.black12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.verified_user_outlined,
                                    color: primary, size: 19),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${s.t('current_role_label')}: ${_roleLabel(widget.currentRole)} · ${s.t('owner_only_notice')}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                            if (isOwner) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 36,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        style: CompactButtonStyles.outlined(
                                            fg: primary, borderColor: primary),
                                        onPressed: () =>
                                            _openStaffInviteDialog(),
                                        icon: const Icon(
                                            Icons.mail_outline_rounded,
                                            size: 15),
                                        label: Text(
                                          s.t('staff_invite_helper'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: FilledButton.icon(
                                        style:
                                            CompactButtonStyles.filled(primary),
                                        onPressed: () => _openRoleDialog(),
                                        icon: const Icon(
                                            Icons.person_add_outlined,
                                            size: 15),
                                        label: Text(
                                          s.t('add_staff_role'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (roles.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.black12),
                          ),
                          child: const Text(
                            'No staff role assignments yet. By default, signed-in admin email acts as Owner.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        )
                      else
                        ...roles.map((r) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: primary.withValues(alpha: 0.12),
                                  child: Icon(Icons.badge_outlined, color: primary),
                                ),
                                title: Text(
                                  r.name.isEmpty ? r.email : '${r.name} (${r.email})',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                ),
                                subtitle: Text('${_roleLabel(r.role)} · ${r.active ? "Active" : "Disabled"}'),
                                trailing: isOwner
                                    ? Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: s.t('staff_invite_helper'),
                                            icon: const Icon(
                                                Icons.send_outlined,
                                                size: 18),
                                            onPressed: () =>
                                                _openStaffInviteDialog(r),
                                          ),
                                          IconButton(
                                            tooltip: s.t('reset_password_email'),
                                            icon: const Icon(
                                                Icons.lock_reset_outlined,
                                                size: 19),
                                            onPressed: () =>
                                                _sendResetEmail(r.email),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.edit_outlined,
                                                size: 19),
                                            onPressed: () =>
                                                _openRoleDialog(existing: r),
                                          ),
                                          IconButton(
                                            icon: const Icon(
                                                Icons.delete_outline,
                                                color: Colors.red,
                                                size: 19),
                                            onPressed: () async {
                                              try {
                                                await widget.service
                                                    .deleteStaffRole(r.id);
                                              } catch (e) {
                                                if (mounted) {
                                                  final msg = e
                                                          .toString()
                                                          .contains(
                                                              'cannot_remove_last_owner')
                                                      ? s.t(
                                                          'cannot_remove_last_owner')
                                                      : s.t('action_failed');
                                                  UiHelpers.showFeedback(
                                                      context, msg,
                                                      isError: true);
                                                }
                                              }
                                            },
                                          ),
                                        ],
                                      )
                                    : null,
                              ),
                            )),
                    ],
                  );
                },
              ),

              // Tab 2: Audit Trail
              StreamBuilder<List<AuditLogEntry>>(
                stream: widget.service.watchAuditLogs(),
                builder: (context, snap) {
                  final q = _auditSearchCtrl.text.trim().toLowerCase();
                  final logs = (snap.data ?? []).where((l) {
                    if (!_auditDateFilter.matches(l.timestamp)) return false;
                    if (q.isEmpty) return true;
                    return l.summary.toLowerCase().contains(q) ||
                        l.action.toLowerCase().contains(q) ||
                        l.actorEmail.toLowerCase().contains(q) ||
                        l.entityType.toLowerCase().contains(q);
                  }).toList();

                  return Column(
                    children: [
                      CompactHeaderBar(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        searchField: CompactSearchField(
                          controller: _auditSearchCtrl,
                          hintText: s.t('search'),
                          hasText: _auditSearchCtrl.text.isNotEmpty,
                          onChanged: (_) => setState(() {}),
                          onClear: () {
                            _auditSearchCtrl.clear();
                            setState(() {});
                          },
                        ),
                        line2Trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CompactDateFilterButton(
                              selection: _auditDateFilter,
                              onChanged: (sel) =>
                                  setState(() => _auditDateFilter = sel),
                              s: s,
                              primaryColor: primary,
                              maxWidth: 118,
                            ),
                            const SizedBox(width: 6),
                            CompactExportMenu<String>(
                              label: s.t('export_menu'),
                              tooltip: s.t('export_menu'),
                              primaryColor: primary,
                              showLabelOnCompact: false,
                              items: [
                                CompactExportEntry(
                                  value: 'xlsx',
                                  icon: Icons.table_view_outlined,
                                  label: s.t('export_excel'),
                                ),
                                CompactExportEntry(
                                  value: 'pdf',
                                  icon: Icons.picture_as_pdf_outlined,
                                  label: s.t('export_pdf'),
                                ),
                              ],
                              onSelected: (choice) async {
                                if (choice == 'xlsx') {
                                  final bytes = ExcelExportService
                                      .buildAnalyticsAndAuditXlsx(
                                    skuRows: const [],
                                    paymentSplit: const [],
                                    expiryAlerts: const [],
                                    reorderSuggestions: const [],
                                    auditLogs: logs,
                                  );
                                  if (!context.mounted) return;
                                  await FileExportBridge.saveOrShareExport(
                                    context,
                                    bytes: bytes,
                                    filename: 'orderdesk_audit_log.xlsx',
                                    mimeType: FileExportBridge.xlsxMime,
                                    title: s.t('tab_audit_log'),
                                    s: s,
                                  );
                                } else if (choice == 'pdf') {
                                  final bytes = await PdfDocumentService
                                      .buildAnalyticsAndAuditPdf(
                                    skuRows: const [],
                                    paymentSplit: const [],
                                    expiryAlerts: const [],
                                    reorderSuggestions: const [],
                                    auditLogs: logs,
                                    profile: widget.profile,
                                  );
                                  if (!context.mounted) return;
                                  await FileExportBridge.presentPdfActions(
                                    context,
                                    bytes: bytes,
                                    filename: 'orderdesk_audit_log.pdf',
                                    title: s.t('tab_audit_log'),
                                    s: s,
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: logs.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        _auditDateFilter.isAll
                                            ? 'No audit events recorded yet'
                                            : s.t('no_records_for_date'),
                                        style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontWeight: FontWeight.w600),
                                      ),
                                      CompactDateEmptyHint(
                                        s: s,
                                        selection: _auditDateFilter,
                                        primaryColor: primary,
                                        onShowAllDates: () => setState(() =>
                                            _auditDateFilter =
                                                DateFilterSelection.all),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(14),
                                itemCount: logs.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 6),
                                itemBuilder: (_, i) {
                                  final log = logs[i];
                                  return Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: Colors.black12),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: primary.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            log.action,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w800,
                                              color: primary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(log.summary,
                                                  style: const TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w600)),
                                              Text(
                                                '${log.actorEmail} (${log.actorRole}) · ${df.format(log.timestamp)}',
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey.shade600),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),

              // Tab 3: Period Lock & Credit Control Policy
              ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.black12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.t('period_lock_month'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 14)),
                        const SizedBox(height: 4),
                        Text(s.t('period_lock_sub'),
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade700)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _lockMonthCtrl,
                                enabled: isOwner,
                                decoration: InputDecoration(
                                  hintText: 'YYYY-MM (e.g. 2026-10)',
                                  isDense: true,
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: !isOwner
                                  ? null
                                  : () => setState(() => _lockMonthCtrl.clear()),
                              child: Text(s.t('clear_lock')),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.t('block_credit_limit_setting'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text(s.t('block_credit_limit_sub'),
                              style: const TextStyle(fontSize: 12)),
                          value: _blockOverCreditLimit,
                          onChanged: isOwner
                              ? (v) => setState(() => _blockOverCreditLimit = v)
                              : null,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: !isOwner || _savingPolicy
                              ? null
                              : () async {
                                  setState(() => _savingPolicy = true);
                                  try {
                                    final nextProfile = widget.profile.copyWith(
                                      lockedPeriodMonth: _lockMonthCtrl.text.trim(),
                                      blockCreditLimitExceeded:
                                          _blockOverCreditLimit,
                                    );
                                    await widget.service
                                        .saveBusinessProfile(nextProfile);
                                    await widget.service.logAudit(
                                      action: 'UPDATE_POLICY',
                                      entityType: 'settings',
                                      summary:
                                          'Period lock="${_lockMonthCtrl.text.trim()}", BlockOverCredit=$_blockOverCreditLimit',
                                      role: widget.currentRole,
                                    );
                                    if (mounted) {
                                      UiHelpers.showFeedback(context, s.t('saved'));
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _savingPolicy = false);
                                    }
                                  }
                                },
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: Text(_savingPolicy ? '...' : s.t('save')),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(s.t('governance_title'))),
      body: body,
    );
  }
}
