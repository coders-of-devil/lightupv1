import 'package:flutter/material.dart';

class TableCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  const TableCard({
    super.key,
    required this.row,
    required this.onStart,
    required this.onEnd,
  });

  @override
  Widget build(BuildContext context) {
    final number = row['table_number'] as int;
    final rate = (row['base_rate_aed'] as num).toDouble();

    final bool hasActiveSession = (row['active_session'] == 1);

    // Softer backgrounds to keep text readable, plus a colored border cue
    final Color bgColor   = hasActiveSession ? Colors.red.shade50   : Colors.green.shade50;
    final Color borderCol = hasActiveSession ? Colors.red.shade300  : Colors.green.shade300;

    // Choose a contrasting foreground color for text/icons based on luminance
    final bool darkBg   = bgColor.computeLuminance() < 0.5;
    final Color fgColor = darkBg ? Colors.white : Colors.black87;
    final Color subFg   = darkBg ? Colors.white70 : Colors.black54;

    final Color accentIcon = hasActiveSession ? Colors.red.shade600 : Colors.green.shade700;

    return Card(
      color: bgColor,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderCol, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: hasActiveSession ? onEnd : onStart,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: fgColor),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Status dot
                    Container(
                      width: 10, height: 10,
                      decoration: BoxDecoration(
                        color: hasActiveSession ? Colors.red : Colors.green,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Table $number',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: hasActiveSession ? 'End Session' : 'Start Session',
                      icon: Icon(
                        hasActiveSession ? Icons.stop_circle_outlined : Icons.play_circle_outline,
                      ),
                      onPressed: hasActiveSession ? onEnd : onStart,
                      color: accentIcon,
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  hasActiveSession ? 'Running' : 'Vacant',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: hasActiveSession ? Colors.red.shade700 : Colors.green.shade800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'AED ${rate.toStringAsFixed(2)}/hr',
                  style: TextStyle(fontSize: 14, color: subFg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
