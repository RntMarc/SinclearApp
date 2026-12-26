import 'dart:developer' as developer;

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/di/app_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_spinner.dart';
import '../../../design/widgets/primitives/design_switch.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/travel_models.dart';
import '../services/travel_service.dart';
import '../travel_error_messages.dart';
import '../widgets/accommodation_picker_sheet.dart';

/// Formular zum Erstellen/Bearbeiten einer Unterkunft innerhalb einer Reise.
class AccommodationFormScreen extends StatefulWidget {
  final String tripId;
  final String? accommodationId;

  const AccommodationFormScreen({
    super.key,
    required this.tripId,
    this.accommodationId,
  });

  @override
  State<AccommodationFormScreen> createState() =>
      _AccommodationFormScreenState();
}

class _AccommodationFormScreenState extends State<AccommodationFormScreen> {
  TravelService get _service => AppScope.of(context).travel;

  final _name = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _mail = TextEditingController();
  final _mapController = MapController();

  bool _isHotel = false;
  LatLng? _location;
  bool _showMapPicker = false;
  bool _initialized = false;
  bool _loading = false;
  bool _saving = false;
  String? _error;
  String? _nameError;

  /// Beim Anlegen gewählte vorhandene Unterkunft (Wiederverwendung).
  TravelAccommodation? _reuse;

  bool get _isEdit => widget.accommodationId != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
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
      final accommodation = await _service.getAccommodationDetail(
        widget.tripId,
        widget.accommodationId!,
      );
      if (!mounted) return;
      setState(() {
        _name.text = accommodation.name;
        _description.text = accommodation.description ?? '';
        _address.text = accommodation.address ?? '';
        _phone.text = accommodation.phone ?? '';
        _mail.text = accommodation.mail ?? '';
        _isHotel = accommodation.ishotel == 1;
        if (accommodation.latitude != null && accommodation.longitude != null) {
          _location = LatLng(accommodation.latitude!, accommodation.longitude!);
          _showMapPicker = true;
        }
        _loading = false;
      });
    } on ApiException catch (e) {
      developer.log('Failed to load accommodation', error: e);
      if (!mounted) return;
      setState(() {
        _error = travelErrorMessage(e);
        _loading = false;
      });
    } catch (e, st) {
      developer.log('Failed to load accommodation', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _error = describeApiError(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickExisting() async {
    setState(() => _saving = true);
    try {
      final catalog = await _service.listAccommodationCatalog();
      if (!mounted) return;
      final chosen = await showAccommodationPicker(
        context,
        options: catalog,
        selectedId: _reuse?.id,
        title: 'Vorhandene Unterkunft wählen',
        searchable: true,
      );
      if (!mounted || chosen == null) return;
      for (final a in catalog) {
        if (a.id == chosen) {
          setState(() {
            _reuse = a;
            _nameError = null;
          });
          break;
        }
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to load catalog', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, describeApiError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (!_isEdit && _reuse != null) {
      setState(() => _saving = true);
      try {
        await _service.linkAccommodation(widget.tripId, _reuse!.id);
        if (!mounted) return;
        if (context.canPop()) {
          context.pop(true);
        } else {
          context.go('/reisen/${widget.tripId}');
        }
      } on ApiException catch (e) {
        if (!mounted) return;
        showDesignToast(context, travelErrorMessage(e));
      } catch (e, st) {
        developer.log('Failed to link accommodation', error: e, stackTrace: st);
        if (!mounted) return;
        showDesignToast(context, describeApiError(e));
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      return;
    }

    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Bitte gib einen Namen an.');
      return;
    }

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _service.updateAccommodation(
          widget.tripId,
          widget.accommodationId!,
          name: name,
          description: _description.text.trim(),
          address: _address.text.trim(),
          phone: _phone.text.trim(),
          mail: _mail.text.trim(),
          isHotel: _isHotel,
          latitude: _location?.latitude,
          longitude: _location?.longitude,
        );
      } else {
        await _service.createAccommodation(
          widget.tripId,
          name: name,
          description: _description.text.trim().isEmpty
              ? null
              : _description.text.trim(),
          address: _address.text.trim().isEmpty ? null : _address.text.trim(),
          phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
          mail: _mail.text.trim().isEmpty ? null : _mail.text.trim(),
          isHotel: _isHotel,
          latitude: _location?.latitude,
          longitude: _location?.longitude,
        );
      }
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(true);
      } else {
        context.go('/reisen/${widget.tripId}');
      }
    } on ApiException catch (e) {
      developer.log('Failed to save accommodation', error: e);
      if (!mounted) return;
      showDesignToast(context, travelErrorMessage(e));
    } catch (e, st) {
      developer.log('Failed to save accommodation', error: e, stackTrace: st);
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
      context.go('/reisen/${widget.tripId}');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _address.dispose();
    _phone.dispose();
    _mail.dispose();
    _mapController.dispose();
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
            title: _isEdit ? 'Unterkunft bearbeiten' : 'Neue Unterkunft',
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
                            if (!_isEdit) ...[
                              _reuseSection(tokens),
                              if (_reuse == null) ...[
                                SizedBox(height: tokens.spaceXl),
                                DesignText(
                                  'Oder neue Unterkunft anlegen',
                                  style: DesignTextStyle.subtitle,
                                  color: tokens.textHigh,
                                ),
                                SizedBox(height: tokens.spaceLg),
                              ],
                            ],
                            if (_isEdit || _reuse == null) ...[
                              DesignTextField(
                                label: 'Name',
                                hint: 'Name der Unterkunft',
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
                              SizedBox(height: tokens.spaceMd),
                              DesignTextField(
                                label: 'Adresse',
                                hint: 'Adresse (optional)',
                                controller: _address,
                              ),
                              SizedBox(height: tokens.spaceMd),
                              _mapPickerSection(tokens),
                              SizedBox(height: tokens.spaceMd),
                              DesignTextField(
                                label: 'Telefon (optional)',
                                hint: 'Telefonnummer',
                                controller: _phone,
                                keyboardType: TextInputType.phone,
                              ),
                              SizedBox(height: tokens.spaceMd),
                              DesignTextField(
                                label: 'E-Mail (optional)',
                                hint: 'E-Mail-Adresse',
                                controller: _mail,
                                keyboardType: TextInputType.emailAddress,
                              ),
                              SizedBox(height: tokens.spaceLg),
                              Row(
                                children: [
                                  Expanded(
                                    child: DesignText(
                                      'Hotel',
                                      style: DesignTextStyle.body,
                                      color: tokens.textHigh,
                                      linkify: false,
                                    ),
                                  ),
                                  DesignSwitch(
                                    value: _isHotel,
                                    semanticLabel: 'Hotel',
                                    onChanged: (v) =>
                                        setState(() => _isHotel = v),
                                  ),
                                ],
                              ),
                            ],
                            SizedBox(height: tokens.spaceXxl),
                            DesignButton(
                              label: _isEdit
                                  ? 'Speichern'
                                  : (_reuse != null
                                        ? 'Übernehmen'
                                        : 'Erstellen'),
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

  Widget _mapPickerSection(DesignTokens tokens) {
    final location = _location;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PressScale(
          onTap: () => setState(() => _showMapPicker = !_showMapPicker),
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          semanticLabel: 'Position auf der Karte wählen',
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: tokens.spaceSm),
            child: Row(
              children: [
                Icon(Icons.map_rounded, size: 18, color: tokens.primary),
                SizedBox(width: tokens.spaceSm),
                Expanded(
                  child: DesignText(
                    location != null
                        ? 'Position auf der Karte gesetzt'
                        : 'Position auf der Karte wählen (optional)',
                    style: DesignTextStyle.body,
                    color: tokens.primary,
                    linkify: false,
                  ),
                ),
                Icon(
                  _showMapPicker
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  color: tokens.primary,
                ),
              ],
            ),
          ),
        ),
        if (_showMapPicker) ...[
          SizedBox(height: tokens.spaceSm),
          DesignMapCard(
            center: location ?? const LatLng(51.1657, 10.4515),
            initialZoom: location != null ? 15 : 6,
            mapController: _mapController,
            height: 220,
            markers: location != null
                ? [
                    designMapMarker(
                      point: location,
                      icon: Icons.hotel_rounded,
                      color: tokens.primary,
                    ),
                  ]
                : const [],
            onMapTap: (_, latLng) => setState(() => _location = latLng),
          ),
          if (location != null) ...[
            SizedBox(height: tokens.spaceSm),
            Row(
              children: [
                Expanded(
                  child: DesignText(
                    '${location.latitude.toStringAsFixed(5)}, '
                    '${location.longitude.toStringAsFixed(5)}',
                    style: DesignTextStyle.label,
                    color: tokens.textLow,
                  ),
                ),
                DesignButton(
                  label: 'Position entfernen',
                  variant: DesignButtonVariant.text,
                  onPressed: () => setState(() => _location = null),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  Widget _reuseSection(DesignTokens tokens) {
    final reuse = _reuse;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(
          'Vorhandene Unterkunft',
          style: DesignTextStyle.label,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceSm),
        if (reuse != null) ...[
          Row(
            children: [
              Icon(Icons.check_circle_rounded, color: tokens.primary, size: 20),
              SizedBox(width: tokens.spaceSm),
              Expanded(
                child: DesignText(
                  reuse.name,
                  style: DesignTextStyle.body,
                  color: tokens.textHigh,
                  linkify: false,
                ),
              ),
            ],
          ),
          if (reuse.address != null && reuse.address!.isNotEmpty) ...[
            SizedBox(height: tokens.spaceXs),
            DesignText(
              reuse.address!,
              style: DesignTextStyle.label,
              color: tokens.textLow,
            ),
          ],
          SizedBox(height: tokens.spaceSm),
        ],
        DesignButton(
          label: reuse == null
              ? 'Vorhandene Unterkunft wählen'
              : 'Andere Unterkunft wählen',
          variant: DesignButtonVariant.outlined,
          icon: Icons.search_rounded,
          onPressed: _saving ? null : _pickExisting,
        ),
        if (reuse != null) ...[
          SizedBox(height: tokens.spaceMd),
          DesignButton(
            label: 'Stattdessen neue Unterkunft anlegen',
            variant: DesignButtonVariant.text,
            onPressed: () => setState(() => _reuse = null),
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
              onPressed: _load,
            ),
          ],
        ),
      ),
    );
  }
}
