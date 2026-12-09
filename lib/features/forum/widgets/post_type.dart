import 'package:material_ui/material_ui.dart';

/// Icon des Beitragstyps (Text, Musik, Video, Web).
IconData postTypeIcon(String type) => switch (type) {
  'music' => Icons.music_note_rounded,
  'video' => Icons.videocam_rounded,
  'web' => Icons.language_rounded,
  _ => Icons.text_fields_rounded,
};

/// Deutsches Label des Beitragstyps.
String postTypeLabel(String type) => switch (type) {
  'music' => 'Musik',
  'video' => 'Video',
  'web' => 'Web',
  _ => 'Text',
};
