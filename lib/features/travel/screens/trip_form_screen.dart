import 'dart:developer' as developer;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/date_utils.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';
import '../widgets/travel_timing_fields.dart';

/// Formular zum Erstellen/Bearbeiten einer Reise.
class TripFormScreen extends StatefulWidget {
  final String? tripId;

  const TripFormScreen({super.key, this.tripId});

  @override
  State<TripFormScreen> createState() => _TripFormScreenState();
}

class _TripFormScreenState extends State<TripFormScreen> {
  TravelService get _service => AppScope.of(context).travel;

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _ticket = TextEditingController();
  final _ticketUrl = TextEditingController();

  TravelTimingInput _timing = const TravelTimingInput(
    allDay: true,
    timezone: 'UTC',
  );

  bool _hasTickets = false;
  bool _initialized = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _nameError;
  String? _timingError;

  bool get _isEdit => widget.tripId != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _timing = TravelTimingInput(
      allDay: true,
      timezone: AppScope.of(context).timeZones.effective,
      startDate: DateTime.now(),
      endDate: DateTime.now(),
    );
    if (_isEdit) {
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final trip = await _service.getTrip(widget.tripId!);
      if (!mounted) return;
      setState(() {
        _name.text = trip.name;
        _description.text = trip.description ?? '';
        _ticket.text = trip.ticket ?? '';
        _ticketUrl.text = trip.ticketUrl ?? '';
        _hasTickets = trip.hastickets == '1';
        _timing = TravelTimingInput(
          allDay: trip.allDay,
          timezone: trip.timezone,
          startDate: trip.startDate,
          endDate: trip.endDate,
          startAt: trip.startAt != null
              ? instantToWallTime(trip.startAt!, trip.timezone)
              : null,
          endAt: trip.endAt != null
              ? instantToWallTime(trip.endAt!, trip.timezone)
              : null,
        );
        _loading = false;
      });
    } on ApiException catch (e) {
      developer.log('Failed to load trip', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load trip', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  bool _validate() {
    String? nameError;
    String? timingError;
    if (_name.text.trim().isEmpty) {
      nameError = 'Bitte gib einen Namen an.';
    }
    if (_timing.allDay) {
      if (_timing.startDate == null || _timing.endDate == null) {
        timingError = 'Bitte gib Start- und Enddatum an.';
      }
    } else {
      if (_timing.startAt == null || _timing.endAt == null) {
        timingError = 'Bitte gib Start- und Endzeit an.';
      }
    }
    setState(() {
      _nameError = nameError;
      _timingError = timingError;
    });
    return nameError == null && timingError == null;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    final name = _name.text.trim();

    setState(() => _saving = true);
    try {
      final ticketText = _hasTickets ? _ticket.text.trim() : '';
      final ticketUrlText = _hasTickets ? _ticketUrl.text.trim() : '';
      if (!_isEdit) {
        await _service.createTrip(
          name: name,
          description: _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          allDay: _timing.allDay,
          timezone: _timing.timezone,
          startDate: _timing.startDate,
          endDate: _timing.endDate,
          startAt: _timing.startAt,
          endAt: _timing.endAt,
          hastickets: _hasTickets,
          ticket: ticketText.isEmpty ? null : ticketText,
          ticketUrl: ticketUrlText.isEmpty ? null : ticketUrlText,
        );
      } else {
        await _service.updateTrip(
          widget.tripId!,
          name: name,
          description: _description.text.trim(),
          allDay: _timing.allDay,
          timezone: _timing.timezone,
          startDate: _timing.startDate,
          endDate: _timing.endDate,
          startAt: _timing.startAt,
          endAt: _timing.endAt,
          hastickets: _hasTickets,
          ticket: ticketText,
          ticketUrl: ticketUrlText,
        );
      }
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go(_isEdit ? '/reisen/${widget.tripId}' : '/reisen');
      }
    } on ApiException catch (e) {
      developer.log('Failed to save trip', error: e);
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to save trip', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(_isEdit ? '/reisen/${widget.tripId}' : '/reisen');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _ticket.dispose();
    _ticketUrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);

    return DesignSurface(
      child: Column(
        children: [
          DesignSubpageHeader(
            leading: DesignIconButton(
              icon: Icons.arrow_back_rounded,
              semanticLabel: 'Zurück',
              tooltip: 'Zurück',
              onPressed: _navigateBack,
            ),
            title: _isEdit ? 'Reise bearbeiten' : 'Neue Reise',
          ),
          Expanded(
            child: _loading
                ? Center(child: DesignSpinner(color: tokens.primary))
                : _error != null
                ? _errorView(tokens)
                : SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      tokens.spaceLg,
                      tokens.spaceSm,
                      tokens.spaceLg,
                      tokens.spaceXl,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DesignTextField(
                              label: 'Name',
                              hint: 'Name der Reise',
                              controller: _name,
                              errorText: _nameError,
                              onChanged: (_) {
                                if (_nameError != null) {
                                  setState(() => _nameError = null);
                                }
                              },
                            ),
                            SizedBox(height: tokens.spaceMd),
                            DesignTextField(
                              label: 'Beschreibung',
                              hint: 'Beschreibung (optional)',
                              controller: _description,
                              maxLines: 3,
                            ),
                            SizedBox(height: tokens.spaceXl),
                            TravelTimingFields(
                              initial: _timing,
                              errorText: _timingError,
                              onChanged: (value) {
                                _timing = value;
                                if (_timingError != null) {
                                  setState(() => _timingError = null);
                                }
                              },
                            ),
                            SizedBox(height: tokens.spaceXl),
                            DesignText(
                              'Tickets',
                              style: DesignTextStyle.label,
                              color: tokens.textLow,
                            ),
                            SizedBox(height: tokens.spaceSm),
                            _ticketSection(tokens),
                            SizedBox(height: tokens.spaceXxl),
                            DesignButton(
                              label: _isEdit ? 'Speichern' : 'Erstellen',
                              fullWidth: true,
                              loading: _saving,
                              onPressed: _saving ? null : _save,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _ticketSection(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DesignText(
                'Tickets für die Reise verwalten',
                style: DesignTextStyle.body,
                color: tokens.textHigh,
                linkify: false,
              ),
            ),
            DesignSwitch(
              value: _hasTickets,
              semanticLabel: 'Tickets für die Reise verwalten',
              onChanged: (v) => setState(() => _hasTickets = v),
            ),
          ],
        ),
        if (_hasTickets) ...[
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Ticket-Informationen',
            hint: 'Hinweise zu den Tickets (optional)',
            controller: _ticket,
          ),
          SizedBox(height: tokens.spaceMd),
          DesignTextField(
            label: 'Ticket-URL (optional)',
            hint: 'https://...',
            controller: _ticketUrl,
            keyboardType: TextInputType.url,
          ),
        ],
      ],
    );
  }

  Widget _errorView(DesignTokens tokens) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(tokens.spaceXl),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DesignText(
              _error!,
              style: DesignTextStyle.body,
              color: tokens.textHigh,
              linkify: false,
            ),
            SizedBox(height: tokens.spaceMd),
            DesignButton(
              label: 'Erneut versuchen',
              variant: DesignButtonVariant.outlined,
              onPressed: _isEdit ? _load : null,
            ),
          ],
        ),
      ),
    );
  }
}
