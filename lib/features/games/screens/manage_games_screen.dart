import 'dart:developer' as developer;

import 'package:material_ui/material_ui.dart';
import '../../../design/widgets/composite/design_refresh_indicator.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_list_tile.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_avatar.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_card.dart';
import '../../../design/widgets/primitives/design_divider.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../settings/models/minecraft_preferences.dart';
import '../../user/models/user_preferences_model.dart';
import '../models/game_catalog.dart';
import '../models/game_models.dart';
import '../utils/game_account.dart';
import '../utils/game_error_messages.dart';
import '../widgets/game_logo.dart';

/// Verwaltet die eigenen verknüpften Spiele-Accounts.
class ManageGamesScreen extends StatefulWidget {
  const ManageGamesScreen({super.key});

  @override
  State<ManageGamesScreen> createState() => _ManageGamesScreenState();
}

class _ManageGamesScreenState extends State<ManageGamesScreen> {
  List<GameAccount> _accounts = const <GameAccount>[];
  bool _minecraftChatEnabled = true;
  bool _savingMinecraftChat = false;
  bool _loading = true;
  String? _error;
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
      _loading = true;
      _error = null;
    });
    try {
      final scope = AppScope.of(context);
      final accounts = await scope.games.listMine();
      final preferences = await scope.user.getPreferences();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _minecraftChatEnabled = preferences.minecraftChatEnabled;
        _loading = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to load game accounts',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = gameErrorMessage(e);
      });
    }
  }

  GameAccount? _accountFor(String game) {
    for (final account in _accounts) {
      if (account.game == game) return account;
    }
    return null;
  }

  Future<void> _selectMinecraftLanguage() async {
    final tokens = DesignTheme.of(context);
    final current = AppScope.of(context).minecraftLanguage.value;
    final selected = await showDesignSheet<MinecraftLanguage>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText(
            'Minecraft-Sprache',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Gilt nur für Titel und Beschreibungen der Minecraft-Erfolge. '
            'Die Sprache der übrigen App bleibt unverändert.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          for (final language in MinecraftLanguage.values)
            DesignListTile(
              leading: Icon(
                current == language
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: current == language ? tokens.primary : tokens.textLow,
              ),
              title: language.label,
              subtitle: language.description,
              padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
              onTap: () => Navigator.pop(context, language),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    AppScope.of(context).minecraftLanguage.value = selected;
  }

  Future<void> _selectMinecraftHiddenAdvancements() async {
    final tokens = DesignTheme.of(context);
    final current = AppScope.of(context).minecraftHiddenAdvancements.value;
    final selected = await showDesignSheet<bool>(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DesignText(
            'Minecraft-Geheimnisse',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            'Versteckte Erfolge werden in der Verzauberungsschrift '
            'dargestellt und lassen sich durch Antippen aufdecken. Die '
            'Einstellung gilt nur für Minecraft.',
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignListTile(
            leading: Icon(
              current
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: current ? tokens.primary : tokens.textLow,
            ),
            title: 'Versteckt (Spoiler-Schrift)',
            subtitle: 'Beim Antippen werden Titel und Beschreibung sichtbar',
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            onTap: () => Navigator.pop(context, true),
          ),
          DesignListTile(
            leading: Icon(
              !current
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: !current ? tokens.primary : tokens.textLow,
            ),
            title: 'Sichtbar',
            subtitle: 'Verborgene Erfolge sofort in normaler Schrift anzeigen',
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            onTap: () => Navigator.pop(context, false),
          ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    AppScope.of(context).minecraftHiddenAdvancements.value = selected;
  }

  Future<void> _toggleMinecraftChat(bool value) async {
    if (_savingMinecraftChat) return;
    setState(() => _savingMinecraftChat = true);
    try {
      final UserPreferences updated = await AppScope.of(context).user
          .updatePreferences(<String, dynamic>{'minecraftChatEnabled': value});
      if (!mounted) return;
      setState(() {
        _minecraftChatEnabled = updated.minecraftChatEnabled;
        _savingMinecraftChat = false;
      });
    } catch (e, st) {
      developer.log(
        'Failed to update Minecraft chat setting',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() => _savingMinecraftChat = false);
      showDesignToast(context, 'Einstellung konnte nicht gespeichert werden.');
    }
  }

  List<Widget> _minecraftSettings(BuildContext context) {
    final scope = AppScope.of(context);
    final tokens = DesignTheme.of(context);
    final minecraftLinked = _accountFor('minecraft') != null;
    return [
      ListenableBuilder(
        listenable: scope.minecraftLanguage,
        builder: (context, _) {
          final language = scope.minecraftLanguage.value;
          return DesignListTile(
            leading: const Icon(Icons.translate_rounded),
            title: 'Minecraft-Sprache',
            subtitle: '${language.label} · nur für Minecraft',
            trailing: const Icon(Icons.chevron_right_rounded),
            padding: EdgeInsets.symmetric(
              vertical: DesignTheme.of(context).spaceSm,
            ),
            onTap: _selectMinecraftLanguage,
          );
        },
      ),
      ListenableBuilder(
        listenable: scope.minecraftHiddenAdvancements,
        builder: (context, _) {
          final hidden = scope.minecraftHiddenAdvancements.value;
          return DesignListTile(
            leading: Icon(
              hidden ? Icons.visibility_off_rounded : Icons.visibility_rounded,
            ),
            title: 'Minecraft-Geheimnisse',
            subtitle:
                '${hidden ? 'Versteckt' : 'Sichtbar'} · nur für Minecraft',
            trailing: const Icon(Icons.chevron_right_rounded),
            padding: EdgeInsets.symmetric(
              vertical: DesignTheme.of(context).spaceSm,
            ),
            onTap: _selectMinecraftHiddenAdvancements,
          );
        },
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DesignListTile(
            leading: const Icon(Icons.chat_bubble_outline_rounded),
            title: 'Minecraft-Chat (DMs)',
            subtitle: !minecraftLinked
                ? 'Kein Minecraft-Account verknüpft'
                : _minecraftChatEnabled
                ? 'Aktiv · DMs erscheinen im Spiel'
                : 'Deaktiviert · keine DMs im Spiel',
            trailing: _savingMinecraftChat
                ? DesignSpinner(size: 24, strokeWidth: 2, color: tokens.primary)
                : DesignSwitch(
                    value: _minecraftChatEnabled,
                    onChanged: minecraftLinked
                        ? (value) => _toggleMinecraftChat(value)
                        : null,
                    semanticLabel: 'Minecraft-Chat aktivieren',
                  ),
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            onTap: minecraftLinked && !_savingMinecraftChat
                ? () => _toggleMinecraftChat(!_minecraftChatEnabled)
                : null,
          ),
          if (minecraftLinked)
            Padding(
              padding: EdgeInsets.only(
                top: tokens.spaceXs,
                bottom: tokens.spaceSm,
              ),
              child: DesignText(
                'Nachrichten erscheinen im Minecraft-Chat und sind für alle '
                'sichtbar, die deinen Bildschirm sehen (z. B. Mitspieler oder '
                'Streams). Dauerhaft umschalten kannst du sie hier; im Spiel '
                'gibt es zusätzlich /dm toggle.',
                style: DesignTextStyle.body,
                color: tokens.textLow,
              ),
            ),
        ],
      ),
    ];
  }

  Future<void> _link(GameDefinition game) async {
    final result = await showDesignSheet<GameAccount>(
      context: context,
      child: _LinkGameSheet(game: game),
    );
    if (result == null || !mounted) return;
    await _load();
  }

  Future<void> _unlink(GameDefinition game, GameAccount account) async {
    final confirmed = await showDesignSheet<bool>(
      context: context,
      child: _UnlinkGameSheet(game: game, account: account),
    );
    if (confirmed != true || !mounted) return;
    try {
      await AppScope.of(context).games.unlink(game.slug);
      if (!mounted) return;
      await _load();
    } catch (e, st) {
      developer.log(
        'Failed to unlink game account',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      showDesignToast(context, gameErrorMessage(e, game: game.slug));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignSurface(
      child: Column(
        children: <Widget>[
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              onPressed: () => context.pop(),
            ),
            title: 'Spiele',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : DesignRefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: EdgeInsets.only(bottom: tokens.spaceXl),
                      children: <Widget>[
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: tokens.spaceLg,
                          ),
                          child: DesignText(
                            'Verknüpfe deine Spiele-Accounts, um Statistiken '
                            'anzusehen und dich mit anderen zu vergleichen. '
                            'Die Verknüpfung und die Statistiken sind für alle '
                            'angemeldeten Beyond-Nutzer sichtbar.',
                            style: DesignTextStyle.body,
                            color: tokens.textLow,
                          ),
                        ),
                        if (_error != null)
                          Padding(
                            padding: EdgeInsets.all(tokens.spaceLg),
                            child: Column(
                              children: <Widget>[
                                DesignText(
                                  _error!,
                                  style: DesignTextStyle.body,
                                  color: tokens.danger,
                                  textAlign: TextAlign.center,
                                ),
                                SizedBox(height: tokens.spaceSm),
                                DesignButton(
                                  label: 'Erneut versuchen',
                                  variant: DesignButtonVariant.outlined,
                                  onPressed: _load,
                                ),
                              ],
                            ),
                          ),
                        SizedBox(height: tokens.spaceMd),
                        for (final (index, game)
                            in gameCatalog
                                .where((g) => g.slug != 'bowling')
                                .indexed) ...<Widget>[
                          if (index > 0) SizedBox(height: tokens.spaceMd),
                          _GameAccountCard(
                            game: game,
                            account: _accountFor(game.slug),
                            onLink: () => _link(game),
                            onUnlink: () =>
                                _unlink(game, _accountFor(game.slug)!),
                            settings: game.slug == 'minecraft'
                                ? _minecraftSettings(context)
                                : const <Widget>[],
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _GameAccountCard extends StatelessWidget {
  const _GameAccountCard({
    required this.game,
    required this.account,
    required this.onLink,
    required this.onUnlink,
    this.settings = const <Widget>[],
  });

  final GameDefinition game;
  final GameAccount? account;
  final VoidCallback onLink;
  final VoidCallback onUnlink;
  final List<Widget> settings;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final linked = account != null;
    final accountIdLabel = gameAccountIdLabel(game.slug);

    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (linked)
                DesignAvatar(
                  imageUrl: account!.avatarUrl,
                  name: account!.displayName ?? game.name,
                  size: 48,
                )
              else
                GameLogo(game: game),
              SizedBox(width: tokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    DesignText(game.name, style: DesignTextStyle.subtitle),
                    SizedBox(height: tokens.spaceXs),
                    DesignText(
                      linked
                          ? (account!.displayName ?? '${game.name}-Account')
                          : 'Nicht verknüpft',
                      style: DesignTextStyle.body,
                      color: linked ? tokens.textHigh : tokens.textLow,
                    ),
                    if (linked) ...<Widget>[
                      SizedBox(height: tokens.spaceXs),
                      DesignText(
                        '$accountIdLabel ${account!.accountId}'
                        '${account!.lastSyncedAt != null ? ' · Zuletzt synchronisiert ${formatRelativeDate(account!.lastSyncedAt!)}' : ''}',
                        style: DesignTextStyle.label,
                        color: tokens.textLow,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spaceLg),
          Wrap(
            spacing: tokens.spaceSm,
            runSpacing: tokens.spaceSm,
            children: <Widget>[
              DesignButton(
                label: linked ? '$accountIdLabel ändern' : 'Verknüpfen',
                icon: linked ? Icons.edit_rounded : Icons.add_link_rounded,
                variant: linked
                    ? DesignButtonVariant.outlined
                    : DesignButtonVariant.filled,
                onPressed: onLink,
              ),
              if (linked)
                DesignButton(
                  label: 'Verknüpfung lösen',
                  variant: DesignButtonVariant.ghost,
                  onPressed: onUnlink,
                ),
            ],
          ),
          if (settings.isNotEmpty) ...<Widget>[
            SizedBox(height: tokens.spaceLg),
            const DesignDivider(),
            SizedBox(height: tokens.spaceSm),
            ...settings,
          ],
        ],
      ),
    );
  }
}

/// Sheet zum Verknüpfen/Ändern einer Account-ID.
class _LinkGameSheet extends StatefulWidget {
  const _LinkGameSheet({required this.game});

  final GameDefinition game;

  @override
  State<_LinkGameSheet> createState() => _LinkGameSheetState();
}

class _LinkGameSheetState extends State<_LinkGameSheet> {
  final TextEditingController _controller = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final accountId = normalizeGameAccountId(
      widget.game.slug,
      _controller.text,
    );
    if (accountId == null) {
      setState(() {
        _error = widget.game.slug == 'minecraft'
            ? 'Bitte gib eine gültige Minecraft-UUID oder einen Spielernamen '
                  '(3–16 Zeichen) ein.'
            : 'Bitte gib eine gültige SteamID3 (max. 10 Ziffern) oder '
                  'SteamID64 ein.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final account = await AppScope.of(
        context,
      ).games.link(widget.game.slug, accountId);
      if (!mounted) return;
      Navigator.of(context).pop(account);
    } catch (e, st) {
      developer.log(
        'Failed to link game account',
        error: e,
        stackTrace: st,
        name: 'games',
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = gameErrorMessage(e, game: widget.game.slug);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    final isMinecraft = widget.game.slug == 'minecraft';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesignText(
            '${widget.game.name} verknüpfen',
            style: DesignTextStyle.subtitle,
          ),
          SizedBox(height: tokens.spaceXs),
          DesignText(
            gameAccountHelp(widget.game.slug),
            style: DesignTextStyle.body,
            color: tokens.textLow,
          ),
          SizedBox(height: tokens.spaceLg),
          DesignTextField(
            hint: gameAccountHint(widget.game.slug),
            controller: _controller,
            keyboardType: isMinecraft
                ? TextInputType.text
                : TextInputType.number,
          ),
          if (_error != null) ...<Widget>[
            SizedBox(height: tokens.spaceSm),
            DesignText(
              _error!,
              style: DesignTextStyle.label,
              color: tokens.danger,
            ),
          ],
          SizedBox(height: tokens.spaceLg),
          Row(
            children: <Widget>[
              Expanded(
                child: DesignButton(
                  label: 'Abbrechen',
                  variant: DesignButtonVariant.outlined,
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                ),
              ),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignButton(
                  label: 'Speichern',
                  loading: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bestätigungs-Sheet für das Lösen einer Verknüpfung.
class _UnlinkGameSheet extends StatelessWidget {
  const _UnlinkGameSheet({required this.game, required this.account});

  final GameDefinition game;
  final GameAccount account;

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const DesignText('Verknüpfung lösen', style: DesignTextStyle.subtitle),
        SizedBox(height: tokens.spaceXs),
        DesignText(
          '${game.name} · ${account.displayName ?? account.accountId}',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceLg),
        const DesignDivider(),
        SizedBox(height: tokens.spaceLg),
        DesignText(
          'Die Verknüpfung wird entfernt. Du kannst den Account jederzeit '
          'erneut hinterlegen.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceLg),
        Row(
          children: <Widget>[
            Expanded(
              child: DesignButton(
                label: 'Abbrechen',
                variant: DesignButtonVariant.outlined,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            SizedBox(width: tokens.spaceSm),
            Expanded(
              child: DesignButton(
                label: 'Verknüpfung lösen',
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
