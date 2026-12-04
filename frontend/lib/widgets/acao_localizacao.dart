import 'package:material_ui/material_ui.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/preferencia_transporte_service.dart';
import 'package:url_launcher/url_launcher.dart';

class AcaoLocalizacao extends StatelessWidget {
  final ItemRoteiro item;
  final Widget child;

  const AcaoLocalizacao({super.key, required this.item, required this.child});

  String get _consulta {
    if (item.latitude != 0 || item.longitude != 0) {
      return '${item.latitude},${item.longitude}';
    }
    return [
      item.endereco,
      item.localNome,
      item.bairroOuRegiao,
    ].where((parte) => parte.trim().isNotEmpty).join(', ');
  }

  Future<void> _abrir(BuildContext context) async {
    final preferencia = PreferenciaTransporteService.instance;
    await preferencia.carregar();
    if (!context.mounted) return;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text('Abrir localização com'),
            ),
            for (final (id, label, icon)
                in [
                  ('google', 'Google Maps', Icons.map_outlined),
                  ('apple', 'Apple Maps', Icons.navigation_outlined),
                  ('waze', 'Waze', Icons.directions_car_outlined),
                  ...AppTransporte.values.map(
                    (app) => (app.name, app.rotulo, Icons.local_taxi_outlined),
                  ),
                ]..sort((a, b) {
                  final idPreferido = preferencia.preferido.name;
                  if (a.$1 == idPreferido) return -1;
                  if (b.$1 == idPreferido) return 1;
                  return 0;
                }))
              ListTile(
                leading: Icon(icon, color: AppColors.activePrimary),
                title: Text(label),
                subtitle: id == preferencia.preferido.name
                    ? const Text('Preferido')
                    : null,
                onTap: () => Navigator.pop(context, id),
              ),
          ],
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;

    final q = Uri.encodeComponent(_consulta);
    final uri = switch (escolha) {
      'apple' => Uri.parse('https://maps.apple.com/?q=$q'),
      'waze' => Uri.parse('https://waze.com/ul?ll=$q&navigate=yes'),
      'uber' => Uri.https('m.uber.com', '/ul/', {
        'action': 'setPickup',
        'dropoff[formatted_address]': _consulta,
      }),
      'noventaENove' => Uri.https('99app.com', '/'),
      'lyft' => Uri.https('lyft.com', '/'),
      'cabify' => Uri.https('cabify.com', '/'),
      _ => Uri.parse('https://www.google.com/maps/search/?api=1&query=$q'),
    };
    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu && context.mounted) {
        final fallback = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$q',
        );
        await launchUrl(fallback, mode: LaunchMode.platformDefault);
      }
    } catch (erro) {
      debugPrint('Não foi possível abrir a localização: $erro');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o mapa.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: _consulta.trim().isEmpty ? null : () => _abrir(context),
    borderRadius: BorderRadius.circular(8),
    child: child,
  );
}
