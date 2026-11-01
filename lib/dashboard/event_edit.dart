import 'package:flutter/material.dart';

import '../data/event_guess.dart';
import '../data/models.dart';
import '../data/sample_data.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'quick_add.dart';

/// 일정 고치기 창. 일정 카드에서 구글 캘린더 일정을 누르면 뜬다.
/// 저장하면 구글 캘린더에도 바로 고쳐지고, 인터넷이 없으면 다시 연결될 때 보낸다.
Future<void> showEventEditDialog(BuildContext context, CalendarEvent event) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _EventEditDialog(event: event),
  );
}

class _EventEditDialog extends StatefulWidget {
  const _EventEditDialog({required this.event});

  final CalendarEvent event;

  @override
  State<_EventEditDialog> createState() => _EventEditDialogState();
}

class _EventEditDialogState extends State<_EventEditDialog> {
  bool _busy = false;
  String? _error;

  Future<bool> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop();
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
      return false;
    }
  }

  Future<bool> _save(CalendarEvent after) => _run(() async {
    await SampleData.instance.updateEvent(widget.event, after);
    SampleData.instance.selectDay(after.start);
  });

  void _delete() => _run(() => SampleData.instance.deleteEvent(widget.event));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.card,
      insetPadding: const EdgeInsets.all(JbSpace.l),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(JbRadius.card),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(JbSpace.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('일정 고치기', style: JbText.cardTitle),
              const SizedBox(height: JbSpace.m),
              EventForm(
                initial: draftFromEvent(widget.event),
                busy: _busy,
                bordered: false,
                submitLabel: '저장',
                onAdd: _save,
                onCancel: () => Navigator.of(context).pop(),
                onDelete: _delete,
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: JbSpace.xs),
                  child: Text(
                    _error!,
                    style: JbText.caption.copyWith(color: c.warning),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
