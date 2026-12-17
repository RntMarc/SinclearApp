import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../design/theme/design_theme.dart';
import '../../../design/widgets/composite/design_app_bar.dart';
import '../../../design/widgets/foundation/design_surface.dart';
import '../../../design/widgets/foundation/design_text.dart';
import '../../../design/widgets/primitives/design_button.dart';
import '../../../design/widgets/primitives/design_icon_button.dart';

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final _controller = MobileScannerController();
  bool _hasScanned = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = DesignTheme.of(context);
    return Scaffold(
      body: DesignSurface(
        child: Column(
          children: <Widget>[
            DesignAppBar(
              title: 'QR-Code scannen',
              leading: DesignIconButton(
                icon: Icons.arrow_back_rounded,
                semanticLabel: 'Zurück',
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: MobileScanner(
                controller: _controller,
                onDetect: (capture) {
                  if (_hasScanned) return;
                  final barcode = capture.barcodes.firstOrNull;
                  if (barcode?.rawValue case final value?) {
                    _hasScanned = true;
                    Navigator.pop(context, value);
                  }
                },
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: EdgeInsets.all(tokens.spaceXl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.error_outline_rounded,
                          size: 48,
                          color: tokens.textLow,
                        ),
                        SizedBox(height: tokens.spaceLg),
                        DesignText(
                          'Kamera nicht verfügbar',
                          style: DesignTextStyle.body,
                          color: tokens.textHigh,
                        ),
                        SizedBox(height: tokens.spaceLg),
                        DesignButton(
                          label: 'Zurück',
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
