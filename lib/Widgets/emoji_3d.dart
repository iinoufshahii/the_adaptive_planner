import 'package:flutter/material.dart';

/// The 3D emoji pictures in `assets/emoji` (Microsoft Fluent Emoji, MIT).
/// Pictures look the same on every phone, unlike emoji typed as text.
enum AppEmoji {
  happy,
  neutral,
  sad,
  angry,
  stressed,
  calm,
  energyHigh('energy_high'),
  energyMedium('energy_medium'),
  energyLow('energy_low'),
  thinking,
  party;

  const AppEmoji([this._file]);

  final String? _file;

  String get asset => 'assets/emoji/${_file ?? name}.png';

  /// The face for a saved mood such as 'Happy'. A thinking face if unknown.
  static AppEmoji forMood(String? mood) => switch (mood?.toLowerCase()) {
        'happy' => happy,
        'neutral' => neutral,
        'sad' => sad,
        'angry' => angry,
        'stressed' => stressed,
        'calm' => calm,
        _ => thinking,
      };
}

class Emoji3D extends StatelessWidget {
  const Emoji3D(this.emoji, {super.key, required this.size, this.label});

  final AppEmoji emoji;
  final double size;

  /// Read aloud by screen readers. Leave out when text beside it says the same.
  final String? label;

  @override
  Widget build(BuildContext context) => Image.asset(
        emoji.asset,
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: label,
        excludeFromSemantics: label == null,
      );
}
