import 'package:flutter/material.dart';
import 'call_engine.dart';

class CallWaitingBanner extends StatelessWidget {
  final bool isArabic;
  final bool allowHold;
  final VoidCallback? onHoldAndAnswer;
  final VoidCallback onEndAndAnswer;
  final VoidCallback onDecline;

  const CallWaitingBanner({
    super.key,
    required this.isArabic,
    required this.allowHold,
    this.onHoldAndAnswer,
    required this.onEndAndAnswer,
    required this.onDecline,
  });

  String tr(String a, String e) => isArabic ? a : e;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: DirectCallEngine.instance,
      builder: (context, _) {
        final w = DirectCallEngine.instance.waitingCall;
        if (w == null) return const SizedBox.shrink();
        final title = w.isGroup && w.groupName.isNotEmpty
            ? '${w.fromName} (${w.groupName})'
            : w.fromName;
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF162231),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF34D399), width: 1.2),
            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    w.isVideo ? Icons.videocam_rounded : Icons.phone_in_talk_rounded,
                    color: const Color(0xFF34D399),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('انتظار المكالمات: $title', 'Call Waiting: $title'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (allowHold && !w.isVideo && onHoldAndAnswer != null)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onHoldAndAnswer,
                      icon: const Icon(Icons.pause_circle_filled_rounded, size: 16),
                      label: Text(
                        tr('تعليق الحالية والرد', 'Hold & Answer'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onEndAndAnswer,
                    icon: const Icon(Icons.call_rounded, size: 16),
                    label: Text(
                      tr('إنهاء الحالية والرد', 'End & Answer'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onDecline,
                    icon: const Icon(Icons.call_end_rounded, size: 16),
                    label: Text(
                      tr('رفض', 'Decline'),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
