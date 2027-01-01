import 'dart:developer' as developer;

import '../../../core/network/api_client.dart';
import '../../auth/services/auth_service.dart';
import '../models/forum_models.dart';

// ignore_for_file: prefer_initializing_formals

class ForumService {
  final ApiClient _api;
  final AuthService _auth;

  ForumService({required ApiClient api, required AuthService auth})
    : _api = api,
      _auth = auth;

  Future<String> _token() => _auth.getAccessToken();

  // --- Forums ---

  Future<ForumListResponse> list({int page = 1, int limit = 20}) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final data = await _api.get(
      '/forums',
      queryParams: params,
      token: await _token(),
    );
    return ForumListResponse.fromJson(data);
  }

  /// Lädt alle für den Nutzer sichtbaren Foren seitenweise.
  Future<List<Forum>> listAll({int pageSize = 50}) async {
    final forums = <Forum>[];
    var page = 1;
    while (true) {
      final response = await list(page: page, limit: pageSize);
      forums.addAll(response.data);
      if (!response.meta.hasMore || response.data.isEmpty) break;
      page++;
    }
    return forums;
  }

  Future<ForumDetail> get(String id) async {
    try {
      final data = await _api.get('/forums/$id', token: await _token());
      return ForumDetail.fromJson(data['data'] as Map<String, dynamic>);
    } on ApiException catch (e) {
      developer.log(
        'ForumService.get($id) failed',
        error: e,
        name: 'forum_service',
        level: 1000,
      );
      rethrow;
    } catch (e, st) {
      developer.log(
        'ForumService.get($id) failed',
        error: e,
        stackTrace: st,
        name: 'forum_service',
        level: 1000,
      );
      rethrow;
    }
  }

  // --- Members ---

  Future<void> join(String id) async {
    await _api.post('/forums/$id/members', token: await _token());
  }

  Future<void> leave(String id) async {
    await _api.delete('/forums/$id/members', token: await _token());
  }

  Future<ForumMemberListResponse> listMembers(String id) async {
    final data = await _api.get('/forums/$id/members', token: await _token());
    return ForumMemberListResponse.fromJson(data);
  }

  // --- Posts ---

  /// Aggregierter Feed über sichtbare Foren (`membersOnly=false`) bzw. nur
  /// abonnierte Foren (`membersOnly=true`, inkl. eigener Reise-Foren).
  Future<FeedPostListResponse> getFeed({
    int page = 1,
    int limit = 20,
    bool membersOnly = false,
    String sort = 'newest',
    int? interactionDays,
    bool onlyWithInteractions = false,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      if (membersOnly) 'membersOnly': '1',
      if (sort != 'newest') 'sort': sort,
      if (sort == 'interactions' && interactionDays != null)
        'interactionDays': interactionDays.toString(),
      if (onlyWithInteractions) 'onlyWithInteractions': '1',
    };
    final data = await _api.get(
      '/forums/feed',
      queryParams: params,
      token: await _token(),
    );
    return FeedPostListResponse.fromJson(data);
  }

  Future<FeedPostListResponse> listPosts(
    String forumId, {
    int page = 1,
    int limit = 20,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final data = await _api.get(
      '/forums/$forumId/posts',
      queryParams: params,
      token: await _token(),
    );
    return FeedPostListResponse.fromJson(data);
  }

  /// Einzelnen Post abrufen, z. B. um aus einer Benachrichtigung heraus
  /// den Post-Text anzuzeigen, ohne die ganze Liste zu laden.
  Future<FeedPost> getPost(String forumId, String postId) async {
    final data = await _api.get(
      '/forums/$forumId/posts/$postId',
      token: await _token(),
    );
    return FeedPost.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<FeedPost> createPost(
    String forumId, {
    String? type,
    required Map<String, dynamic> content,
    bool isDraft = true,
  }) async {
    final body = FeedPostCreateRequest(
      type: type,
      content: content,
      isDraft: isDraft,
    ).toJson();
    final data = await _api.post(
      '/forums/$forumId/posts',
      body: body,
      token: await _token(),
    );
    return FeedPost.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> deletePost(String forumId, String postId) async {
    await _api.delete('/forums/$forumId/posts/$postId', token: await _token());
  }

  Future<FeedPostListResponse> listDrafts(
    String forumId, {
    int page = 1,
    int limit = 20,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
    };
    final data = await _api.get(
      '/forums/$forumId/posts/drafts',
      queryParams: params,
      token: await _token(),
    );
    return FeedPostListResponse.fromJson(data);
  }

  Future<FeedPost> publishPost(String forumId, String postId) async {
    final data = await _api.post(
      '/forums/$forumId/posts/$postId/publish',
      token: await _token(),
    );
    return FeedPost.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<FeedPost> updatePost(
    String forumId,
    String postId, {
    required Map<String, dynamic> content,
  }) async {
    final data = await _api.put(
      '/forums/$forumId/posts/$postId',
      body: {'content': content},
      token: await _token(),
    );
    return FeedPost.fromJson(data['data'] as Map<String, dynamic>);
  }

  /// Setzt oder hebt den automatischen Löschschutz (3-Jahres-Frist) auf.
  /// Nur für Administratoren erlaubt.
  Future<FeedPost> setPostKeepForever(
    String forumId,
    String postId, {
    required bool keepForever,
  }) async {
    final data = await _api.put(
      '/forums/$forumId/posts/$postId/retention',
      body: {'keepForever': keepForever},
      token: await _token(),
    );
    return FeedPost.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> votePost(String forumId, String postId) async {
    await _api.post(
      '/forums/$forumId/posts/$postId/vote',
      token: await _token(),
    );
  }

  Future<void> removeVotePost(String forumId, String postId) async {
    await _api.delete(
      '/forums/$forumId/posts/$postId/vote',
      token: await _token(),
    );
  }

  // --- Comments ---

  Future<FeedPostCommentListResponse> listComments(
    String forumId,
    String postId,
  ) async {
    final data = await _api.get(
      '/forums/$forumId/posts/$postId/comments',
      token: await _token(),
    );
    return FeedPostCommentListResponse.fromJson(data);
  }

  Future<FeedPostComment> createComment(
    String forumId,
    String postId, {
    required String text,
    String? parentId,
  }) async {
    final body = <String, dynamic>{'text': text};
    if (parentId != null) body['parentId'] = parentId;
    final data = await _api.post(
      '/forums/$forumId/posts/$postId/comments',
      body: body,
      token: await _token(),
    );
    return FeedPostComment.fromJson(data['data'] as Map<String, dynamic>);
  }

  Future<void> deleteComment(
    String forumId,
    String postId,
    String commentId,
  ) async {
    await _api.delete(
      '/forums/$forumId/posts/$postId/comments/$commentId',
      token: await _token(),
    );
  }
}
