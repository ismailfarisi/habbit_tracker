import 'package:flutter/material.dart';

/// The image is decorative. Dates, counts and progress stay live at any text scale.
class PracticeBanner extends StatelessWidget {
  const PracticeBanner({super.key, required this.title, required this.done,
    required this.total, this.subtitle, required this.unit});

  final String title;
  final String? subtitle;
  final int done;
  final int total;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    return Container(
      constraints: const BoxConstraints(minHeight: 124),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: const Color(0xff012f32),
        image: DecorationImage(
          image: const AssetImage('assets/dusk.webp'),
          alignment: Alignment.centerRight,
          fit: BoxFit.cover,
          opacity: large ? .25 : 1,
        ),
      ),
      child: Container(
        alignment: Alignment.centerLeft,
        constraints: const BoxConstraints(minHeight: 124),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [Color(0xff002c30), Color(0xca002c30), Colors.transparent],
            stops: [0, .49, .74]),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: FractionallySizedBox(
          widthFactor: large ? 1 : .64,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: text.titleLarge?.copyWith(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
            if (subtitle != null)
              Text(subtitle!, style: text.bodyMedium?.copyWith(color: const Color(0xffd2f6ed))),
            if (total > 0) ...[
              const SizedBox(height: 9),
              Text('$done of $total $unit', style: text.titleSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w500)),
              const SizedBox(height: 8),
              ExcludeSemantics(child: LinearProgressIndicator(
                minHeight: 7, borderRadius: BorderRadius.circular(8),
                backgroundColor: Colors.white24, color: const Color(0xff91efb5),
                value: done / total,
              )),
            ],
          ]),
        ),
      ),
    );
  }
}
