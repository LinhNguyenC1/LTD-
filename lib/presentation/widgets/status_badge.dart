import 'package:flutter/material.dart';
import '../../data/models/food.dart';
import '../../core/theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.result, this.fontSize = 12});
  final Result result;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: getResultBg(result),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(getResultIcon(result),
              size: fontSize + 2, color: getResultColor(result)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              getResultText(result),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: getResultColor(result),
                fontSize: fontSize,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
