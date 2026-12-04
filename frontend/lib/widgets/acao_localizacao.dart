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
    return partesLocalizacaoItem(item).join(', ');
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
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Abrir localização com',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final (id, label, icon) in [
              (
                'mapa:${preferencia.mapaPreferido.name}',
                preferencia.mapaPreferido.rotulo,
                Icons.map_outlined,
              ),
              (
                'transporte:${preferencia.preferido.name}',
                preferencia.preferido.rotulo,
                Icons.local_taxi_outlined,
              ),
            ])
              ListTile(
                leading: Icon(icon, color: AppColors.activePrimary),
                title: Text(label),
                subtitle: Text(id.startsWith('mapa:') ? 'Mapa' : 'Transporte'),
                onTap: () => Navigator.pop(context, id),
              ),
          ],
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;

    final q = Uri.encodeComponent(_consulta);
    final mapaPreferido = switch (preferencia.mapaPreferido) {
      AppMapa.apple => Uri.parse('https://maps.apple.com/?q=$q'),
      AppMapa.google => Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$q',
      ),
    };
    final uri = switch (escolha) {
      'mapa:apple' => Uri.parse('https://maps.apple.com/?q=$q'),
      'mapa:google' => Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$q',
      ),
      'transporte:uber' => _linkUber(),
      'transporte:noventaENove' => Uri(scheme: 'taxis99', host: 'call'),
      'transporte:lyft' => _linkLyft(),
      'transporte:cabify' => Uri(scheme: 'cabify'),
      'transporte:waze' => _linkWaze(),
      _ => mapaPreferido,
    };
    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu && context.mounted) {
        await launchUrl(mapaPreferido, mode: LaunchMode.platformDefault);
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

  Uri _linkUber() {
    final query = <String, String>{
      'pickup': 'my_location',
      'dropoff[nickname]': item.nome,
      'dropoff[formatted_address]': _consulta,
    };
    if (item.latitude != 0 || item.longitude != 0) {
      query['dropoff[latitude]'] = item.latitude.toString();
      query['dropoff[longitude]'] = item.longitude.toString();
    }
    return Uri(scheme: 'uber', host: 'riderequest', queryParameters: query);
  }

  Uri _linkLyft() {
    final query = <String, String>{'id': 'lyft'};
    if (item.latitude != 0 || item.longitude != 0) {
      query['destination[latitude]'] = item.latitude.toString();
      query['destination[longitude]'] = item.longitude.toString();
    }
    return Uri(scheme: 'lyft', host: 'ridetype', queryParameters: query);
  }

  Uri _linkWaze() {
    if (item.latitude != 0 || item.longitude != 0) {
      return Uri.https('waze.com', '/ul', {
        'll': '${item.latitude},${item.longitude}',
        'navigate': 'yes',
      });
    }
    return Uri.https('waze.com', '/ul', {'q': _consulta, 'navigate': 'yes'});
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: _consulta.trim().isEmpty ? null : () => _abrir(context),
    borderRadius: BorderRadius.circular(8),
    child: child,
  );
}
