import 'package:flutter/material.dart';
import '../ui/brand.dart';

class HomeNotice extends StatelessWidget {
  const HomeNotice({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    final title = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Brand.navy,
      ),
    );
    final fitShortLine =
        text.length <= 42 && MediaQuery.textScalerOf(context).scale(13) <= 13;
    return Material(
      color: Brand.lane300,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              scrollable: true,
              title: const Text('Thông báo'),
              content: Text(text),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Đóng'),
                ),
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.campaign_rounded, size: 21, color: Brand.navy),
                const SizedBox(width: 8),
                Expanded(
                  child: fitShortLine
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: title,
                        )
                      : title,
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Brand.navy,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
