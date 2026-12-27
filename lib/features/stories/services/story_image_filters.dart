import 'dart:ui';

/// Definition eines Instagram-artigen Farbfilters für den Story-Editor.
///
/// [matrix] ist eine 4×5-Farbmatrix für [ColorFilter.matrix] (Translationsspalte
/// an Indizes 4, 9, 14, 19 im Wertebereich `0..255`).
class StoryFilterPreset {
  final String id;
  final String name;
  final List<double> matrix;

  const StoryFilterPreset({
    required this.id,
    required this.name,
    required this.matrix,
  });
}

/// Identitätsmatrix für [ColorFilter.matrix].
const List<double> kIdentityColorMatrix = [
  1, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// Kuratierte Farbfilter-Presets des Story-Editors.
const List<StoryFilterPreset> kStoryFilterPresets = [
  StoryFilterPreset(
    id: 'original',
    name: 'Original',
    matrix: kIdentityColorMatrix,
  ),
  StoryFilterPreset(
    id: 'warm',
    name: 'Warm',
    matrix: [
      1.10, 0.04, 0.00, 0, 8, //
      0.02, 1.03, 0.00, 0, 3, //
      0.00, 0.00, 0.88, 0, -6, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'cool',
    name: 'Kühl',
    matrix: [
      0.92, 0.00, 0.02, 0, -4, //
      0.00, 1.02, 0.03, 0, 2, //
      0.02, 0.04, 1.12, 0, 10, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'vivid',
    name: 'Vivid',
    matrix: [
      1.26, -0.11, -0.05, 0, -6, //
      -0.07, 1.22, -0.05, 0, -6, //
      -0.07, -0.12, 1.29, 0, -6, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'vintage',
    name: 'Vintage',
    matrix: [
      0.92, 0.18, 0.06, 0, 12, //
      0.08, 0.88, 0.07, 0, 8, //
      0.05, 0.12, 0.72, 0, 14, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'faded',
    name: 'Matte',
    matrix: [
      0.86, 0.04, 0.04, 0, 22, //
      0.04, 0.86, 0.04, 0, 22, //
      0.04, 0.04, 0.88, 0, 24, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'dramatic',
    name: 'Drama',
    matrix: [
      1.18, -0.04, -0.04, 0, -18, //
      -0.04, 1.16, -0.04, 0, -18, //
      -0.03, -0.04, 1.15, 0, -14, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'mono_contrast',
    name: 'S/W Stark',
    matrix: [
      0.36, 0.71, 0.13, 0, -18, //
      0.36, 0.71, 0.13, 0, -18, //
      0.36, 0.71, 0.13, 0, -18, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
  StoryFilterPreset(
    id: 'mono_soft',
    name: 'S/W Sanft',
    matrix: [
      0.30, 0.59, 0.11, 0, 10, //
      0.30, 0.59, 0.11, 0, 10, //
      0.30, 0.59, 0.11, 0, 12, //
      0.00, 0.00, 0.00, 1, 0, //
    ],
  ),
];

/// Sucht das Filter-Preset zu [id] (fällt auf `original` zurück).
StoryFilterPreset storyFilterById(String id) {
  for (final preset in kStoryFilterPresets) {
    if (preset.id == id) return preset;
  }
  return kStoryFilterPresets.first;
}

/// Interpoliert linear zwischen [kIdentityColorMatrix] (`0.0`) und [target]
/// (`1.0`).
List<double> interpolateColorMatrix(List<double> target, double intensity) {
  final t = intensity.clamp(0.0, 1.0);
  if (t <= 0.0) return List<double>.of(kIdentityColorMatrix);
  if (t >= 1.0) return List<double>.of(target);
  return [
    for (var i = 0; i < 20; i++)
      kIdentityColorMatrix[i] + (target[i] - kIdentityColorMatrix[i]) * t,
  ];
}

/// Liefert den aktiven [ColorFilter] oder `null`, wenn kein Filter aktiv ist.
ColorFilter? buildStoryColorFilter(String filterId, double intensity) {
  if (filterId == 'original' || intensity <= 0.001) return null;
  final preset = storyFilterById(filterId);
  if (preset.id == 'original') return null;
  return ColorFilter.matrix(interpolateColorMatrix(preset.matrix, intensity));
}
