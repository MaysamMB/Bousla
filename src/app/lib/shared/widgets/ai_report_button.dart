import 'package:flutter/material.dart';

import '../../app_services.dart';
import '../../data/repositories/ai_report_repository.dart';
import '../../l10n/app_localizations.dart';

/// Shown under an AI failure: lets the instructor or student tell the team
/// it happened, with an optional comment. The dialog says exactly what is
/// sent (see [AiReport]); nothing is sent without pressing "Send".
class AiReportButton extends StatelessWidget {
  const AiReportButton({
    super.key,
    required this.feature,
    required this.problem,
    required this.role,
    this.detail,
  });

  final String feature;
  final String problem;

  /// `instructor` or `student`.
  final String role;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        key: ValueKey('ai-report-$feature'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => _AiReportDialog(
            report: AiReport(
              feature: feature,
              problem: problem,
              role: role,
              language: Localizations.localeOf(context).languageCode,
              detail: cleanAiDetail(detail),
            ),
            repository: ServicesScope.of(context).aiReports,
          ),
        ),
        icon: const Icon(Icons.flag_outlined, size: 18),
        label: Text(l.aiReportButton),
      ),
    );
  }
}

class _AiReportDialog extends StatefulWidget {
  const _AiReportDialog({required this.report, required this.repository});

  final AiReport report;
  final AiReportRepository repository;

  @override
  State<_AiReportDialog> createState() => _AiReportDialogState();
}

class _AiReportDialogState extends State<_AiReportDialog> {
  final _comment = TextEditingController();
  var _sending = false;
  var _failed = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _failed = false;
    });
    final r = widget.report;
    try {
      await widget.repository.send(AiReport(
        feature: r.feature,
        problem: r.problem,
        role: r.role,
        language: r.language,
        detail: r.detail,
        comment: _comment.text.trim(),
      ));
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(l.aiReportSent)));
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final detail = widget.report.detail;
    return AlertDialog(
      title: Text(l.aiReportTitle),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.aiReportWhatIsSent),
              if (detail != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    detail,
                    textDirection: TextDirection.ltr,
                    style: theme.textTheme.bodySmall,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ai-report-comment'),
                controller: _comment,
                maxLength: AiReport.maxComment,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: l.aiReportComment,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_failed)
                Text(
                  l.aiReportFailed,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('ai-report-send'),
          onPressed: _sending ? null : _send,
          child: Text(l.aiReportSend),
        ),
      ],
    );
  }
}
