import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/di/app_scope.dart';
import '../../../core/image/image_compressor.dart';
import '../../../core/services/location_service.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_bottom_sheet.dart';
import '../../../design/widgets/composite/design_map_card.dart';
import '../../../design/widgets/composite/design_map_marker.dart';
import '../../../design/widgets/composite/design_subpage_header.dart';
import '../../../design/widgets/composite/design_toast.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';
import '../../../design/widgets/primitives/design_text_field.dart';
import '../../../design/widgets/primitives/press_scale.dart';
import '../models/explore_models.dart';

class SubmitPlaceScreen extends StatefulWidget {
  final ExploreSubmission? initial;

  const SubmitPlaceScreen({super.key, this.initial});

  @override
  State<SubmitPlaceScreen> createState() => _SubmitPlaceScreenState();
}

class _SubmitPlaceScreenState extends State<SubmitPlaceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _websiteController = TextEditingController();
  final _mapLinkController = TextEditingController();
  final _commentController = TextEditingController();
  final _noteController = TextEditingController();
  final _mapController = MapController();

  LatLng? _selectedLocation;
  int _rating = 0;
  Uint8List? _imageBytes;
  bool _submitting = false;
  String? _error;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final s = widget.initial!;
      _nameController.text = s.name;
      _addressController.text = s.address ?? '';
      _websiteController.text = s.website ?? '';
      _mapLinkController.text = s.mapLink ?? '';
      _commentController.text = s.comment ?? '';
      _noteController.text = s.note ?? '';
      _selectedLocation = LatLng(s.latitude, s.longitude);
      _rating = s.rating ?? 0;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _websiteController.dispose();
    _mapLinkController.dispose();
    _commentController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1000,
      maxHeight: 1000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final rawBytes = await picked.readAsBytes();
    final compressed = compressImage(rawBytes);
    if (compressed == null) {
      if (!mounted) return;
      setState(() => _error = 'Bild konnte nicht verarbeitet werden.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _imageBytes = compressed;
      _error = null;
    });
  }

  void _showImagePicker() {
    final tokens = DesignTheme.of(context);
    showDesignSheet<bool>(
      context: context,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignText(
              'Foto hinzufügen',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            SizedBox(height: tokens.spaceLg),
            DesignButton(
              variant: DesignButtonVariant.outlined,
              icon: Icons.camera_alt_rounded,
              label: 'Kamera',
              fullWidth: true,
              onPressed: () => Navigator.pop(context, true),
            ),
            SizedBox(height: tokens.spaceSm),
            DesignButton(
              variant: DesignButtonVariant.outlined,
              icon: Icons.photo_library_rounded,
              label: 'Galerie',
              fullWidth: true,
              onPressed: () => Navigator.pop(context, false),
            ),
            if (_imageBytes != null) ...[
              SizedBox(height: tokens.spaceSm),
              DesignButton(
                variant: DesignButtonVariant.text,
                icon: Icons.delete_outline_rounded,
                label: 'Foto entfernen',
                fullWidth: true,
                onPressed: () {
                  Navigator.pop(context);
                  setState(() => _imageBytes = null);
                },
              ),
            ],
          ],
        ),
      ),
    ).then((useCamera) {
      if (useCamera == null || !mounted) return;
      _pickImage(useCamera ? ImageSource.camera : ImageSource.gallery);
    });
  }

  Future<void> _useCurrentLocation() async {
    try {
      final position = await LocationService.determinePosition();
      if (!mounted) return;
      final latLng = LatLng(position.latitude, position.longitude);
      setState(() => _selectedLocation = latLng);
      _mapController.move(latLng, 15);
    } on LocationServicesOffException {
      if (!mounted) return;
      showDesignToast(context, 'Standortdienste sind deaktiviert.');
    } on LocationPermissionDeniedForeverException {
      if (!mounted) return;
      showDesignToast(
        context,
        'Standortzugriff wurde dauerhaft verweigert. '
        'Bitte in den App-Einstellungen aktivieren.',
        tone: DesignToastTone.warning,
        actionLabel: 'Einstellungen',
        onAction: Geolocator.openAppSettings,
      );
    } on LocationPermissionDeniedException {
      if (!mounted) return;
      showDesignToast(context, 'Standortzugriff wurde verweigert.');
    } catch (e, st) {
      developer.log('Failed to get location', error: e, stackTrace: st);
      if (!mounted) return;
      showDesignToast(context, 'Standort konnte nicht ermittelt werden.');
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (_selectedLocation == null) {
      setState(() => _error = 'Bitte wähle einen Standort auf der Karte.');
      return;
    }
    if (_rating == 0) {
      setState(() => _error = 'Bitte vergebe eine Bewertung (1–5 Sterne).');
      return;
    }
    if (_commentController.text.trim().isEmpty) {
      setState(() => _error = 'Bitte schreibe einen Bewertungskommentar.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final explore = AppScope.of(context).explore;
      final photo = _imageBytes != null ? base64Encode(_imageBytes!) : null;

      if (_isEditing) {
        final request = ExploreSubmissionUpdateRequest(
          name: _nameController.text.trim(),
          address: _addressController.text.trim().isEmpty
              ? null
              : _addressController.text.trim(),
          latitude: _selectedLocation!.latitude,
          longitude: _selectedLocation!.longitude,
          photo: photo,
          mapLink: _mapLinkController.text.trim().isEmpty
              ? null
              : _mapLinkController.text.trim(),
          website: _websiteController.text.trim().isEmpty
              ? null
              : _websiteController.text.trim(),
          rating: _rating,
          comment: _commentController.text.trim(),
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        );
        await explore.updateSubmission(widget.initial!.id, request);
      } else {
        final request = ExploreSubmissionCreateRequest(
          name: _nameController.text.trim(),
          address: _addressController.text.trim().isEmpty
              ? null
              : _addressController.text.trim(),
          latitude: _selectedLocation!.latitude,
          longitude: _selectedLocation!.longitude,
          photo: photo,
          mapLink: _mapLinkController.text.trim().isEmpty
              ? null
              : _mapLinkController.text.trim(),
          website: _websiteController.text.trim().isEmpty
              ? null
              : _websiteController.text.trim(),
          rating: _rating,
          comment: _commentController.text.trim(),
          note: _noteController.text.trim().isEmpty
              ? null
              : _noteController.text.trim(),
        );
        await explore.createSubmission(request);
      }

      if (!mounted) return;
      showDesignToast(
        context,
        _isEditing
            ? 'Einreichung aktualisiert.'
            : 'Ort eingereicht. Ein Admin prüft deine Meldung.',
      );
      context.pop(true);
    } catch (e, st) {
      developer.log('Failed to submit place', error: e, stackTrace: st);
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Fehler beim Speichern. Bitte versuche es erneut.';
      });
    }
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
              onPressed: () => context.pop(),
            ),
            title: _isEditing ? 'Einreichung bearbeiten' : 'Ort einreichen',
          ),
          Expanded(child: _buildBody(tokens)),
        ],
      ),
    );
  }

  Widget _buildBody(DesignTokens tokens) {
    return Form(
      key: _formKey,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          tokens.spaceLg,
          tokens.spaceLg,
          tokens.spaceLg,
          tokens.spaceXl,
        ),
        children: [
          _buildMapSection(tokens),
          SizedBox(height: tokens.spaceLg),
          _buildImageSection(tokens),
          SizedBox(height: tokens.spaceLg),
          _buildFormFields(tokens),
          SizedBox(height: tokens.spaceLg),
          _buildRatingSection(tokens),
          SizedBox(height: tokens.spaceLg),
          if (_error != null) ...[
            DesignText(
              _error!,
              style: DesignTextStyle.body,
              color: tokens.danger,
            ),
            SizedBox(height: tokens.spaceLg),
          ],
          DesignButton(
            variant: DesignButtonVariant.filled,
            label: _submitting
                ? (_isEditing ? 'Aktualisiere...' : 'Sende ab...')
                : (_isEditing ? 'Aktualisieren' : 'Absenden'),
            fullWidth: true,
            loading: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }

  Widget _buildMapSection(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            DesignText(
              'Standort',
              style: DesignTextStyle.subtitle,
              color: tokens.textHigh,
            ),
            const Spacer(),
            DesignButton(
              variant: DesignButtonVariant.text,
              icon: Icons.my_location_rounded,
              label: 'Aktueller Standort',
              onPressed: _useCurrentLocation,
            ),
          ],
        ),
        SizedBox(height: tokens.spaceSm),
        DesignText(
          'Tippe auf die Karte, um den Standort zu wählen.',
          style: DesignTextStyle.body,
          color: tokens.textLow,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignMapCard(
          height: 250,
          mapController: _mapController,
          center: _selectedLocation ?? const LatLng(51.1657, 10.4515),
          initialZoom: _selectedLocation != null ? 15 : 6,
          onMapTap: (_, latLng) {
            setState(() => _selectedLocation = latLng);
          },
          markers: _selectedLocation != null
              ? [
                  designMapMarker(
                    point: _selectedLocation!,
                    icon: Icons.location_on_rounded,
                    color: tokens.danger,
                  ),
                ]
              : const [],
        ),
        if (_selectedLocation != null) ...[
          SizedBox(height: tokens.spaceSm),
          DesignText(
            '${_selectedLocation!.latitude.toStringAsFixed(5)}, '
            '${_selectedLocation!.longitude.toStringAsFixed(5)}',
            style: DesignTextStyle.label,
            color: tokens.textLow,
          ),
        ],
      ],
    );
  }

  Widget _buildImageSection(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(
          'Foto (optional)',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        if (_imageBytes != null)
          Stack(
            alignment: Alignment.topRight,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                child: Image.memory(
                  _imageBytes!,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
              Positioned(
                top: tokens.spaceXs,
                right: tokens.spaceXs,
                child: DesignIconButton(
                  icon: Icons.close_rounded,
                  tinted: true,
                  semanticLabel: 'Foto entfernen',
                  onPressed: () => setState(() => _imageBytes = null),
                ),
              ),
            ],
          )
        else
          PressScale(
            onTap: _showImagePicker,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            semanticLabel: 'Foto hinzufügen',
            child: Container(
              height: 120,
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(tokens.radiusMd),
                border: Border.all(color: tokens.border, width: 1.5),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_a_photo_rounded,
                      size: 32,
                      color: tokens.textLow,
                    ),
                    SizedBox(height: tokens.spaceSm),
                    DesignText(
                      'Foto hinzufügen',
                      style: DesignTextStyle.body,
                      color: tokens.textLow,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFormFields(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignTextField(
          controller: _nameController,
          label: 'Name des Ortes *',
          hint: 'Name des Ortes',
          prefixIcon: Icons.store_rounded,
        ),
        SizedBox(height: tokens.spaceMd),
        DesignTextField(
          controller: _addressController,
          label: 'Adresse (optional)',
          hint: 'Straße, Hausnummer, Ort',
          prefixIcon: Icons.location_on_outlined,
        ),
        SizedBox(height: tokens.spaceMd),
        DesignTextField(
          controller: _websiteController,
          label: 'Website (optional)',
          hint: 'https://…',
          prefixIcon: Icons.language_rounded,
        ),
        SizedBox(height: tokens.spaceMd),
        DesignTextField(
          controller: _mapLinkController,
          label: 'Google Maps Link (optional)',
          hint: 'https://maps.google.com/…',
          prefixIcon: Icons.map_rounded,
        ),
        SizedBox(height: tokens.spaceMd),
        DesignTextField(
          controller: _noteController,
          label: 'Notiz für Admins (optional)',
          hint: 'Zusätzliche Hinweise',
          prefixIcon: Icons.info_outline_rounded,
        ),
      ],
    );
  }

  Widget _buildRatingSection(DesignTokens tokens) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DesignText(
          'Bewertung *',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (i) {
            final filled = i < _rating;
            return DesignIconButton(
              icon: filled ? Icons.star_rounded : Icons.star_border_rounded,
              semanticLabel: '${i + 1} von 5 Sternen',
              onPressed: () => setState(() => _rating = i + 1),
            );
          }),
        ),
        SizedBox(height: tokens.spaceMd),
        DesignText(
          'Bewertungskommentar *',
          style: DesignTextStyle.subtitle,
          color: tokens.textHigh,
        ),
        SizedBox(height: tokens.spaceSm),
        DesignTextField(
          controller: _commentController,
          hint: 'Dein Kommentar zur Bewertung…',
          prefixIcon: Icons.comment_outlined,
          maxLines: 4,
        ),
      ],
    );
  }
}
