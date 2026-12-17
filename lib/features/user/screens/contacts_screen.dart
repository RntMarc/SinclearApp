import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../models/user_models.dart';
import '../widgets/user_card.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final List<UserBasePublic> users = [];
  final Set<String> closeFriendIds = <String>{};
  bool isLoading = true;
  String? error;
  String? currentUserId;
  bool _hasLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoaded) {
      _hasLoaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      isLoading = true;
      error = null;
    });
    try {
      final scope = AppScope.of(context);
      final loaded = await scope.user.listAll();
      if (!mounted) return;
      setState(() {
        users
          ..clear()
          ..addAll(loaded);
        closeFriendIds
          ..clear()
          ..addAll(loaded.where((u) => u.isCloseFriend).map((u) => u.id));
        currentUserId = scope.auth.userId;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Kontakte konnten nicht geladen werden.';
        isLoading = false;
      });
    }
  }

  Future<void> _toggleCloseFriend(UserBasePublic user) async {
    final scope = AppScope.of(context);
    final wasCloseFriend = closeFriendIds.contains(user.id);
    setState(() {
      wasCloseFriend
          ? closeFriendIds.remove(user.id)
          : closeFriendIds.add(user.id);
    });
    try {
      if (wasCloseFriend) {
        await scope.user.unmarkCloseFriend(user.id);
      } else {
        await scope.user.markCloseFriend(user.id);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        wasCloseFriend
            ? closeFriendIds.add(user.id)
            : closeFriendIds.remove(user.id);
      });
      showDesignToast(context, 'Enge-Freunde-Status konnte nicht geändert werden.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return DesignSurface(
        child: Center(
          child: DesignSpinner(
            color: DesignTheme.of(context).primary,
          ),
        ),
      );
    }

    if (error != null) {
      return DesignSurface(
        child: DesignRefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesignText(error!, style: DesignTextStyle.body),
                    const SizedBox(height: 16),
                    DesignButton(
                      label: 'Erneut versuchen',
                      variant: DesignButtonVariant.outlined,
                      onPressed: _load,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (users.isEmpty) {
      return DesignSurface(
        child: DesignRefreshIndicator(
          onRefresh: _load,
          child: const SingleChildScrollView(
            child: Center(
              child: DesignText(
                'Keine Kontakte gefunden.',
                style: DesignTextStyle.body,
              ),
            ),
          ),
        ),
      );
    }

    final tokens = DesignTheme.of(context);
    return DesignSurface(
      child: DesignRefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(
            tokens.spaceLg,
            tokens.spaceSm,
            tokens.spaceLg,
            tokens.spaceXl,
          ),
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index];
            final isSelf = user.id == currentUserId;
            return Padding(
              padding: EdgeInsets.only(
                bottom: index == users.length - 1 ? 0 : tokens.spaceMd,
              ),
              child: UserCard(
                user: user,
                isSelf: isSelf,
                isCloseFriend: closeFriendIds.contains(user.id),
                onToggleCloseFriend: isSelf
                    ? null
                    : () => _toggleCloseFriend(user),
                onTap: () => context.push('/kontakte/${user.id}'),
              ),
            );
          },
        ),
      ),
    );
  }
}
