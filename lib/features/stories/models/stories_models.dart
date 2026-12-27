/// Allowlist der Story-Reaktions-Emojis. Bewusst eigenständig von den
/// Chat-Reaktionen (`kReactionEmojis`) gepflegt; spiegelt aktuell
/// `StoryReactionService::ALLOWED_EMOJIS` der API (normalisiert, ohne
/// Unicode-Variation-Selectoren).
const List<String> kStoryReactionEmojis = [
  '👍',
  '❤',
  '😂',
  '😮',
  '😢',
  '🎉',
  '🔥',
  '👏',
];

/// Eine Emoji-Reaktion auf eine Story (genau eine pro Nutzer).
class StoryReaction {
  final String userId;
  final String displayName;
  final String? avatar;
  final String emoji;
  final String createdAt;

  const StoryReaction({
    required this.userId,
    this.displayName = '',
    this.avatar,
    required this.emoji,
    required this.createdAt,
  });

  /// Ob [userId] der Verfasser dieser Reaktion ist.
  bool isMine(String? userId) => userId != null && this.userId == userId;

  factory StoryReaction.fromJson(Map<String, dynamic> json) => StoryReaction(
    userId: json['userId'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    avatar: json['avatar'] as String?,
    emoji: json['emoji'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
  );
}

/// Antwort von `GET|PUT|DELETE /stories/{id}/reaction(s)`.
class StoryReactionsResponse {
  final List<StoryReaction> data;

  const StoryReactionsResponse({required this.data});

  factory StoryReactionsResponse.fromJson(Map<String, dynamic> json) {
    return StoryReactionsResponse(
      data: (json['data'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StoryReaction.fromJson)
          .toList(),
    );
  }
}

/// Typ eines interaktiven Story-Overlays (`StoryOverlay`).
enum StoryOverlayType {
  mention('mention'),
  forumPost('forum_post'),
  explorePlace('explore_place'),
  recipe('recipe');

  const StoryOverlayType(this.apiValue);

  final String apiValue;

  static StoryOverlayType? fromApi(String? raw) {
    return switch (raw) {
      'mention' => StoryOverlayType.mention,
      'forum_post' => StoryOverlayType.forumPost,
      'explore_place' => StoryOverlayType.explorePlace,
      'recipe' => StoryOverlayType.recipe,
      _ => null,
    };
  }
}

/// Eingabe-DTO eines interaktiven Overlays für `POST /stories`.
///
/// Alle Koordinaten sind normalisiert relativ zum finalen Bild (`0..1`),
/// [rotation] ist im Bogenmaß (Radiant).
class StoryOverlayInput {
  final StoryOverlayType type;
  final String targetId;
  final double x;
  final double y;
  final double width;
  final double height;
  final double rotation;

  const StoryOverlayInput({
    required this.type,
    required this.targetId,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotation = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'type': type.apiValue,
    'targetId': targetId,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'rotation': rotation,
  };
}

/// Serverseitig gespeichertes und aufgelöstes interaktives Story-Overlay
/// aus `GET /stories` bzw. `GET /stories/{id}`.
class StoryOverlay {
  final String id;
  final StoryOverlayType type;
  final String targetId;
  final String? parentId;
  final String label;
  final double x;
  final double y;
  final double width;
  final double height;
  final double rotation;
  final bool available;

  const StoryOverlay({
    required this.id,
    required this.type,
    required this.targetId,
    this.parentId,
    required this.label,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.rotation = 0.0,
    this.available = true,
  });

  /// Ziel-Route in `go_router`, oder `null`, wenn nicht auflösbar.
  String? get route {
    if (!available || targetId.isEmpty) return null;
    return switch (type) {
      StoryOverlayType.mention => '/kontakte/$targetId',
      StoryOverlayType.forumPost =>
        (parentId != null && parentId!.isNotEmpty)
            ? '/forum/$parentId/beitrag/$targetId'
            : null,
      StoryOverlayType.explorePlace => '/entdecken/$targetId',
      StoryOverlayType.recipe => '/rezepte/$targetId',
    };
  }

  /// Kurzer Text für die Bestätigungs-Pill im Story-Viewer.
  String get actionLabel {
    if (!available) return 'Inhalt nicht mehr verfügbar';
    final clean = label.trim();
    return switch (type) {
      StoryOverlayType.mention =>
        clean.isEmpty
            ? 'Profil öffnen'
            : '${clean.startsWith('@') ? clean : '@$clean'} · Profil öffnen',
      StoryOverlayType.forumPost => 'Beitrag öffnen',
      StoryOverlayType.explorePlace => 'Ort ansehen',
      StoryOverlayType.recipe => 'Rezept ansehen',
    };
  }

  static StoryOverlay? tryFromJson(Map<String, dynamic> json) {
    final parsedType = StoryOverlayType.fromApi(json['type'] as String?);
    if (parsedType == null) return null;
    return StoryOverlay(
      id: json['id'] as String? ?? '',
      type: parsedType,
      targetId: json['targetId'] as String? ?? '',
      parentId: json['parentId'] as String?,
      label: json['label'] as String? ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 0.5,
      y: (json['y'] as num?)?.toDouble() ?? 0.5,
      width: (json['width'] as num?)?.toDouble() ?? 0.2,
      height: (json['height'] as num?)?.toDouble() ?? 0.08,
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
      available: json['available'] as bool? ?? true,
    );
  }
}

List<StoryOverlay> _parseOverlays(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final entry in raw)
      if (entry is Map<String, dynamic>) ?StoryOverlay.tryFromJson(entry),
  ];
}

/// Eine einzelne Story eines Nutzers.
///
/// `image` ist Base64 (ggf. mit `data:`-Präfix) oder eine Low-Data-Vorschau-URL
/// und wird von `DesignAdaptiveImage` dargestellt.
class Story {
  final String id;
  final String? tripId;
  final String image;
  final String? caption;
  final List<StoryOverlay> overlays;
  final String createdAt;
  final String expiresAt;
  final bool viewed;

  const Story({
    required this.id,
    this.tripId,
    required this.image,
    this.caption,
    this.overlays = const [],
    required this.createdAt,
    required this.expiresAt,
    this.viewed = false,
  });

  /// Erzeugt eine Kopie mit optional aktualisierten Feldern.
  Story copyWith({String? tripId, bool clearTripId = false, bool? viewed}) {
    return Story(
      id: id,
      tripId: clearTripId ? null : (tripId ?? this.tripId),
      image: image,
      caption: caption,
      overlays: overlays,
      createdAt: createdAt,
      expiresAt: expiresAt,
      viewed: viewed ?? this.viewed,
    );
  }

  /// Prüft, ob die Story zum angegebenen UTC-Zeitpunkt bereits abgelaufen ist.
  bool isExpiredAt(DateTime nowUtc) {
    final normalized = expiresAt.contains('T')
        ? (expiresAt.endsWith('Z') ? expiresAt : '${expiresAt}Z')
        : '${expiresAt.replaceFirst(' ', 'T')}Z';
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return false;
    return !parsed.isAfter(nowUtc.toUtc());
  }

  factory Story.fromJson(Map<String, dynamic> json) {
    return Story(
      id: json['id'] as String,
      tripId: json['tripId'] as String?,
      image: json['image'] as String,
      caption: json['caption'] as String?,
      overlays: _parseOverlays(json['overlays']),
      createdAt: json['createdAt'] as String,
      expiresAt: json['expiresAt'] as String,
      viewed: json['viewed'] as bool? ?? false,
    );
  }
}

/// Eine nach Autor gruppierte Gruppe des Story-Feeds.
///
/// Innerhalb von [stories] sind Einträge chronologisch sortiert (`alt -> neu`).
class StoryFeedGroup {
  final String userId;
  final String displayName;
  final String? avatar;
  final List<Story> stories;

  const StoryFeedGroup({
    required this.userId,
    required this.displayName,
    this.avatar,
    required this.stories,
  });

  /// Erzeugt eine Kopie mit ersetzter Story-Liste.
  StoryFeedGroup copyWith({List<Story>? stories}) {
    return StoryFeedGroup(
      userId: userId,
      displayName: displayName,
      avatar: avatar,
      stories: stories ?? this.stories,
    );
  }

  /// Baut eine Einzel-Gruppe aus einer [StoryDetail]-Antwort (`GET /stories/{id}`),
  /// z. B. für Deep-Links auf abgelaufene Reise-Erinnerungen oder Moderationsfälle.
  factory StoryFeedGroup.fromDetail(StoryDetail detail) {
    return StoryFeedGroup(
      userId: detail.author.userId,
      displayName: detail.author.displayName,
      avatar: detail.author.avatar,
      stories: [
        Story(
          id: detail.id,
          tripId: detail.tripId,
          image: detail.image,
          caption: detail.caption,
          overlays: detail.overlays,
          createdAt: detail.createdAt,
          expiresAt: detail.expiresAt,
          viewed: detail.viewed,
        ),
      ],
    );
  }

  factory StoryFeedGroup.fromJson(Map<String, dynamic> json) {
    return StoryFeedGroup(
      userId: json['userId'] as String,
      displayName: json['displayName'] as String? ?? '',
      avatar: json['avatar'] as String?,
      stories: (json['stories'] as List? ?? const [])
          .map((e) => Story.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Partitionierte Gruppen für die horizontale Dashboard-Story-Leiste.
///
/// Reihenfolge: eigener Eintrag (`ownGroup`), danach Kontakte mit ungelesenen
/// Stories (`unreadGroups`), danach komplett gesehene Kontakte (`readGroups`).
class StoryBarPartition {
  final StoryFeedGroup? ownGroup;
  final List<StoryFeedGroup> unreadGroups;
  final List<StoryFeedGroup> readGroups;

  const StoryBarPartition({
    required this.ownGroup,
    required this.unreadGroups,
    required this.readGroups,
  });

  /// Alle fremden Gruppen in Leisten-Reihenfolge (ungelesen vor gesehen).
  List<StoryFeedGroup> get otherGroups => [...unreadGroups, ...readGroups];
}

/// Antwort von `GET /stories` (ungepaginiert, kein `meta`).
class StoryFeedResponse {
  final List<StoryFeedGroup> data;

  const StoryFeedResponse({required this.data});

  factory StoryFeedResponse.fromJson(Map<String, dynamic> json) {
    return StoryFeedResponse(
      data: (json['data'] as List? ?? const [])
          .map((e) => StoryFeedGroup.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Request-Body für `POST /stories`.
class StoryCreateRequest {
  final String image;
  final String? caption;
  final String? tripId;
  final List<StoryOverlayInput> overlays;

  const StoryCreateRequest({
    required this.image,
    this.caption,
    this.tripId,
    this.overlays = const [],
  });

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{'image': image};
    if (caption != null) map['caption'] = caption;
    if (tripId != null && tripId!.isNotEmpty) map['tripId'] = tripId;
    if (overlays.isNotEmpty) {
      map['overlays'] = [for (final o in overlays) o.toJson()];
    }
    return map;
  }
}

/// Detaillierte Story-Antwort von `GET /stories/{id}`.
///
/// Enthält zusätzlich zum Feed-Autor die `viewCount`-Information
/// sowie vollständige Author-Daten.
class StoryDetail {
  final String id;
  final String? tripId;
  final String? tripName;
  final String image;
  final String? caption;
  final List<StoryOverlay> overlays;
  final String createdAt;
  final String expiresAt;
  final bool viewed;
  final int viewCount;
  final StoryAuthor author;

  const StoryDetail({
    required this.id,
    this.tripId,
    this.tripName,
    required this.image,
    this.caption,
    this.overlays = const [],
    required this.createdAt,
    required this.expiresAt,
    this.viewed = false,
    this.viewCount = 0,
    required this.author,
  });

  factory StoryDetail.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    final author = rawUser is Map<String, dynamic>
        ? StoryAuthor.fromJson(rawUser)
        : StoryAuthor(userId: json['userId'] as String? ?? '', displayName: '');
    return StoryDetail(
      id: json['id'] as String,
      tripId: json['tripId'] as String?,
      tripName: json['tripName'] as String?,
      image: json['image'] as String,
      caption: json['caption'] as String?,
      overlays: _parseOverlays(json['overlays']),
      createdAt: json['createdAt'] as String,
      expiresAt: json['expiresAt'] as String,
      viewed: json['viewed'] as bool? ?? false,
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
      author: author,
    );
  }
}

/// Autor-Information einer Story (aus `GET /stories/{id}`).
class StoryAuthor {
  final String userId;
  final String displayName;
  final String? avatar;

  const StoryAuthor({
    required this.userId,
    required this.displayName,
    this.avatar,
  });

  factory StoryAuthor.fromJson(Map<String, dynamic> json) {
    return StoryAuthor(
      userId: (json['id'] ?? json['userId']) as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      avatar: json['avatar'] as String?,
    );
  }
}

/// Einzelner Viewer-Eintrag aus `GET /stories/{id}/viewers`.
class StoryViewerItem {
  final String userId;
  final String displayName;
  final String? avatar;
  final String viewedAt;

  const StoryViewerItem({
    required this.userId,
    required this.displayName,
    this.avatar,
    required this.viewedAt,
  });

  factory StoryViewerItem.fromJson(Map<String, dynamic> json) {
    return StoryViewerItem(
      userId: json['userId'] as String,
      displayName: json['displayName'] as String? ?? '',
      avatar: json['avatar'] as String?,
      viewedAt: json['viewedAt'] as String,
    );
  }
}

/// Antwort von `GET /stories/{id}`.
class StoryDetailResponse {
  final StoryDetail data;

  const StoryDetailResponse({required this.data});

  factory StoryDetailResponse.fromJson(Map<String, dynamic> json) {
    return StoryDetailResponse(
      data: StoryDetail.fromJson(json['data'] as Map<String, dynamic>),
    );
  }
}

/// Antwort von `GET /stories/{id}/viewers`.
class StoryViewersResponse {
  final List<StoryViewerItem> data;

  const StoryViewersResponse({required this.data});

  factory StoryViewersResponse.fromJson(Map<String, dynamic> json) {
    return StoryViewersResponse(
      data: (json['data'] as List? ?? const [])
          .map((e) => StoryViewerItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
