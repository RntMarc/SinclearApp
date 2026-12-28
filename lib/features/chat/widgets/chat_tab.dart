import 'dart:async';
import '../../../design/widgets/composite/design_refresh_indicator.dart';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_conversation_tile.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../models/chat_models.dart';
import 'new_chat_sheet.dart';

final _log = Logger('chat.ui');

/// Chat-Reiter im Home-Screen: Konversationsliste mit Unread-Badges.
///
/// Hält den Sync-Loop des [ChatService] aktiv, solange der Tab sichtbar
/// ist, und aktualisiert die Unread-Registry beim Öffnen.
class ChatTab extends StatefulWidget {
  const ChatTab({super.key});

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  AppScope? _scope;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _scope = AppScope.of(context);
    _scope!.chat.registerActive();
    unawaited(_load());
  }

  @override
  void dispose() {
    _scope?.chat.unregisterActive();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    final scope = _scope;
    if (scope == null) return;
    try {
      await scope.chat.refreshConversations(force: force);
      await scope.notification.refreshUnread(
        token: await scope.auth.getAccessToken(),
      );
    } catch (e, st) {
      _log.severe('ChatTab load failed', e, st);
    }
  }

  void _openNewChat() {
    final scope = _scope;
    if (scope == null) return;
    showDesignSheet(context: context, child: const NewChatSheet());
  }

  /// Vorschau der letzten Nachricht; Bild- und Stickernachrichten zeigen statt
  /// eines leeren Textes ein passendes Label.
  static String? _previewText(ChatMessageSummary? summary) {
    if (summary == null) return null;
    if (summary.deleted) return 'Nachricht gelöscht';
    if (summary.type == 'sticker') return 'Sticker';
    final hasImages = summary.type == 'image' && summary.attachmentCount > 0;
    if (!hasImages) return summary.content;
    final label = summary.content.isNotEmpty
        ? summary.content
        : (summary.attachmentCount == 1
              ? 'Bild'
              : '${summary.attachmentCount} Bilder');
    return '📷 $label';
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final tokens = DesignTheme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([scope.chat, scope.notification]),
      builder: (context, _) {
        final conversations = scope.chat.conversations;
        return Column(
          children: [
            _ChatHeader(onNewChat: _openNewChat),
            Expanded(
              child: DesignRefreshIndicator(
                onRefresh: () => _load(force: true),
                child: conversations.isEmpty
                    ? const _EmptyState()
                    : ListView.builder(
                        padding: EdgeInsets.only(top: tokens.spaceSm),
                        itemCount: conversations.length,
                        itemBuilder: (context, index) {
                          final conversation = conversations[index];
                          final other = conversation.otherUser;
                          final typing =
                              scope
                                  .chat
                                  .typingUsers[conversation.id]
                                  ?.isNotEmpty ==
                              true;
                          final isGroup = conversation.type == 'group';
                          final isOnline =
                              other != null &&
                              scope.chat.isPresent(conversation.id, other.id);
                          final isOnlineViaMinecraft =
                              other != null &&
                              scope.chat.isPresentInMinecraft(
                                conversation.id,
                                other.id,
                              );
                          final displayName =
                              other?.displayName.isNotEmpty == true
                              ? other!.displayName
                              : (conversation.name?.isNotEmpty == true
                                    ? conversation.name!
                                    : 'Unbekannt');
                          return DesignConversationTile(
                            name: displayName,
                            avatarUrl: other?.avatar ?? conversation.image,
                            userId: isGroup ? null : other?.id,
                            lastMessage: _previewText(conversation.lastMessage),
                            lastMessageAt: conversation.lastMessage?.createdAt,
                            unreadCount: conversation.unreadCount,
                            isTyping: typing,
                            isOnline: isOnline,
                            isOnlineViaMinecraft: isOnlineViaMinecraft,
                            onlineCount: isGroup
                                ? scope.chat.presentCount(conversation.id)
                                : null,
                            memberCount: isGroup
                                ? conversation.memberCount
                                : null,
                            onTap: () =>
                                context.push('/chat/${conversation.id}'),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Kopfzeile des Chat-Tabs: Titel plus Button für eine neue Unterhaltung.
class _ChatHeader extends StatelessWidget {
  final VoidCallback onNewChat;

  const _ChatHeader({required this.onNewChat});

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        tokens.spaceLg,
        tokens.spaceMd,
        tokens.spaceMd,
        tokens.spaceXs,
      ),
      child: Row(
        children: [
          Expanded(
            child: DesignText(
              'Nachrichten',
              style: DesignTextStyle.title,
              color: tokens.textHigh,
            ),
          ),
          DesignIconButton(
            icon: Icons.edit_rounded,
            tinted: true,
            onPressed: onNewChat,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(
          padding: EdgeInsets.all(tokens.spaceXl),
          child: Column(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 48,
                color: tokens.textLow,
              ),
              SizedBox(height: tokens.spaceMd),
              const DesignText(
                'Noch keine Nachrichten',
                style: DesignTextStyle.subtitle,
              ),
              SizedBox(height: tokens.spaceSm),
              DesignText(
                'Tippe auf das Stift-Symbol, um eine '
                'Unterhaltung zu starten.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
