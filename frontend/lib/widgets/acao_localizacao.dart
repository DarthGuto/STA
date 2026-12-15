import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/preferencia_transporte_service.dart';
import 'package:frontend/state/app_state.dart';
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

  String get _consultaMapa {
    final endereco = partesLocalizacaoItem(item).join(', ').trim();
    if (item.localizacaoConfirmada && endereco.isNotEmpty) {
      final nome = item.nome.trim();
      if (nome.isNotEmpty &&
          !endereco.toLowerCase().contains(nome.toLowerCase())) {
        return '$nome, $endereco';
      }
      return endereco;
    }
    return _consulta;
  }

  Future<void> _abrir(BuildContext context) async {
    final preferencia = PreferenciaTransporteService.instance;
    await preferencia.carregar();
    if (!context.mounted) return;
    final confirmada = item.localizacaoConfirmada;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                confirmada ? 'Abrir localização com' : 'Buscar localização',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ListTile(
              leading: Icon(Icons.map_outlined, color: AppColors.activePrimary),
              title: Text(
                confirmada
                    ? preferencia.mapaPreferido.rotulo
                    : 'Buscar no mapa (${preferencia.mapaPreferido.rotulo})',
              ),
              subtitle: Text(confirmada ? 'Mapa' : 'Localização ainda a confirmar'),
              onTap: () => Navigator.pop(
                context,
                'mapa:${preferencia.mapaPreferido.name}',
              ),
            ),
            if (confirmada)
              ListTile(
                leading: Icon(
                  Icons.local_taxi_outlined,
                  color: AppColors.activePrimary,
                ),
                title: Text(preferencia.preferido.rotulo),
                subtitle: const Text('Transporte'),
                onTap: () => Navigator.pop(
                  context,
                  'transporte:${preferencia.preferido.name}',
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Text(
                  'Confirme o endereço ou a unidade antes de abrir apps de transporte.',
                  style: TextStyle(
                    color: AppColors.textDark.withValues(alpha: 0.65),
                    fontSize: 12.5,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (escolha == null || !context.mounted) return;

    final q = Uri.encodeComponent(_consultaMapa);
    final mapaPreferido = switch (preferencia.mapaPreferido) {
      AppMapa.apple => Uri.parse('https://maps.apple.com/?q=$q'),
      AppMapa.google => Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$q',
      ),
    };
    switch (escolha) {
      case 'transporte:uber':
        await _abrirUber(context, mapaPreferido);
        return;
      case 'transporte:noventaENove':
        await _abrir99(context, mapaPreferido);
        return;
      case 'transporte:lyft':
        await _abrirLyft(context, mapaPreferido);
        return;
      case 'transporte:cabify':
        await _abrirCabify(context, mapaPreferido);
        return;
      case 'transporte:waze':
        await _abrirWaze(context, mapaPreferido);
        return;
    }

    final uri = switch (escolha) {
      'mapa:apple' => Uri.parse('https://maps.apple.com/?q=$q'),
      'mapa:google' => Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$q',
      ),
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

  Future<({double lat, double lng})?> _geocodificarTexto(
    String textoBusca,
  ) async {
    try {
      final res = await const MethodChannel('sta/geocoder')
          .invokeMapMethod<String, dynamic>('geocode', {'address': textoBusca});
      final lat = (res?['latitude'] as num?)?.toDouble();
      final lng = (res?['longitude'] as num?)?.toDouble();
      if (lat != null && lng != null) return (lat: lat, lng: lng);
    } catch (_) {}

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'json',
        'limit': '1',
        'q': textoBusca,
      });
      final resp = await http
          .get(uri, headers: {'User-Agent': 'SimpleTripApp/1.0'})
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        final lista = jsonDecode(resp.body);
        if (lista is List && lista.isNotEmpty && lista.first is Map) {
          final primeiro = lista.first as Map;
          final lat = double.tryParse(primeiro['lat']?.toString() ?? '');
          final lng = double.tryParse(primeiro['lon']?.toString() ?? '');
          if (lat != null && lng != null) return (lat: lat, lng: lng);
        }
      }
    } catch (_) {}
    return null;
  }

  Future<({double lat, double lng})?> _resolverCoordenadasSeNecessario() async {
    if (item.latitude != 0 || item.longitude != 0) {
      return (lat: item.latitude, lng: item.longitude);
    }
    if (!item.localizacaoConfirmada) {
      return null;
    }
    final partes = partesLocalizacaoItem(item);
    final destinoRoteiro = StaAppState.instance.roteiros
        .where((r) => r.id == item.roteiroId)
        .firstOrNull
        ?.destino
        .trim();
    final consultas = <String>[
      if (partes.isNotEmpty) partes.join(', ').trim(),
      if (item.nome.trim().isNotEmpty && partes.isNotEmpty)
        '${item.nome.trim()}, ${partes.first}',
      if (item.nome.trim().isNotEmpty &&
          destinoRoteiro != null &&
          destinoRoteiro.isNotEmpty)
        '${item.nome.trim()}, $destinoRoteiro',
      if (item.nome.trim().isNotEmpty) item.nome.trim(),
    ];

    final vistas = <String>{};
    for (final textoBusca in consultas) {
      if (textoBusca.isEmpty || !vistas.add(textoBusca.toLowerCase())) continue;
      final coords = await _geocodificarTexto(textoBusca);
      if (coords != null) {
        debugPrint('Geocodificado [$textoBusca] -> ${coords.lat},${coords.lng}');
        return coords;
      }
    }
    debugPrint('Geocoding sem resultado para [${item.nome}]');
    return null;
  }

  String _montarQueryUber({double? lat, double? lng}) {
    final endereco = partesLocalizacaoItem(item).join(', ').trim();
    final params = <String, String>{
      'action': 'setPickup',
      'pickup': 'my_location',
      if (item.nome.trim().isNotEmpty) 'dropoff[nickname]': item.nome.trim(),
      if (endereco.isNotEmpty || lat != null)
        'dropoff[formatted_address]':
            endereco.isNotEmpty ? endereco : _consulta,
      if (lat != null && lng != null) ...{
        'dropoff[latitude]': lat.toString(),
        'dropoff[longitude]': lng.toString(),
      },
    };
    return params.entries
        .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
        .join('&');
  }

  Future<void> _abrirUber(BuildContext context, Uri mapaPreferido) async {
    final coords = await _resolverCoordenadasSeNecessario();
    final query = _montarQueryUber(lat: coords?.lat, lng: coords?.lng);
    final universal = Uri.parse('https://m.uber.com/ul/?$query');
    final nativo = Uri.parse('uber://riderequest?$query');

    try {
      final abriuUniversal = await launchUrl(
        universal,
        mode: LaunchMode.externalNonBrowserApplication,
      );
      if (abriuUniversal) return;
      final abriuNativo = await launchUrl(
        nativo,
        mode: LaunchMode.externalApplication,
      );
      if (!abriuNativo && context.mounted) {
        await launchUrl(mapaPreferido, mode: LaunchMode.platformDefault);
      }
    } catch (erro) {
      debugPrint('Não foi possível abrir o Uber: $erro');
      if (context.mounted) {
        await launchUrl(mapaPreferido, mode: LaunchMode.platformDefault);
      }
    }
  }

  Future<void> _lancarComFallback(
    BuildContext context,
    Uri uri,
    Uri mapaPreferido, {
    LaunchMode modoPrimario = LaunchMode.externalApplication,
    Uri? fallbackSecundario,
    LaunchMode modoSecundario = LaunchMode.externalApplication,
  }) async {
    debugPrint('Abrindo transporte: $uri');
    try {
      final abriu = await launchUrl(uri, mode: modoPrimario);
      if (abriu) return;
      if (fallbackSecundario != null) {
        debugPrint('Tentando fallback de transporte: $fallbackSecundario');
        final abriuSecundario = await launchUrl(
          fallbackSecundario,
          mode: modoSecundario,
        );
        if (abriuSecundario) return;
      }
      if (context.mounted) {
        await launchUrl(mapaPreferido, mode: LaunchMode.platformDefault);
      }
    } catch (erro) {
      debugPrint('Não foi possível abrir o transporte ($uri): $erro');
      if (fallbackSecundario != null) {
        try {
          final abriuSecundario = await launchUrl(
            fallbackSecundario,
            mode: modoSecundario,
          );
          if (abriuSecundario) return;
        } catch (_) {}
      }
      if (context.mounted) {
        await launchUrl(mapaPreferido, mode: LaunchMode.platformDefault);
      }
    }
  }

  Future<void> _abrir99(BuildContext context, Uri mapaPreferido) async {
    final coords = await _resolverCoordenadasSeNecessario();
    final endereco = partesLocalizacaoItem(item).join(', ').trim();
    final titulo = item.nome.trim().isNotEmpty ? item.nome.trim() : endereco;
    final params = <String, String>{
      if (coords != null) ...{
        'dropoff_latitude': coords.lat.toString(),
        'dropoff_longitude': coords.lng.toString(),
      },
      if (titulo.isNotEmpty) 'dropoff_title': titulo,
      if (endereco.isNotEmpty) 'dropoff_address': endereco,
    };
    final uri = Uri(
      scheme: 'taxis99',
      host: 'call',
      queryParameters: params.isEmpty ? null : params,
    );
    await _lancarComFallback(context, uri, mapaPreferido);
  }

  Future<void> _abrirLyft(BuildContext context, Uri mapaPreferido) async {
    final coords = await _resolverCoordenadasSeNecessario();
    final endereco = partesLocalizacaoItem(item).join(', ').trim();
    final params = <String, String>{
      'id': 'lyft',
      if (coords != null) ...{
        'destination[latitude]': coords.lat.toString(),
        'destination[longitude]': coords.lng.toString(),
      },
      if (endereco.isNotEmpty) 'destination[address]': endereco,
    };
    final query = params.entries
        .map((e) => '${e.key}=${Uri.encodeComponent(e.value)}')
        .join('&');
    final universal = Uri(
      scheme: 'https',
      host: 'lyft.com',
      path: '/ride',
      query: query,
    );
    final nativo = Uri(scheme: 'lyft', host: 'ridetype', query: query);
    await _lancarComFallback(
      context,
      universal,
      mapaPreferido,
      modoPrimario: LaunchMode.externalNonBrowserApplication,
      fallbackSecundario: nativo,
    );
  }

  Future<void> _abrirCabify(BuildContext context, Uri mapaPreferido) async {
    final coords = await _resolverCoordenadasSeNecessario();
    final endereco = partesLocalizacaoItem(item).join(', ').trim();
    final nome = item.nome.trim().isNotEmpty ? item.nome.trim() : endereco;
    final stop = <String, dynamic>{
      if (coords != null) 'loc': [coords.lat, coords.lng],
      if (nome.isNotEmpty) 'name': nome,
      if (endereco.isNotEmpty) 'address': endereco,
    };
    final jsonQuery = stop.isEmpty
        ? null
        : 'json=${Uri.encodeComponent(jsonEncode({'stops': [stop]}))}';
    final uri = jsonQuery == null
        ? Uri(scheme: 'cabify')
        : Uri(
            scheme: 'cabify',
            host: 'cabify',
            path: '/journey',
            query: jsonQuery,
          );
    final universal = jsonQuery == null
        ? null
        : Uri(
            scheme: 'https',
            host: 'cabify.com',
            path: '/journey',
            query: jsonQuery,
          );
    await _lancarComFallback(
      context,
      uri,
      mapaPreferido,
      fallbackSecundario: universal,
    );
  }

  Future<void> _abrirWaze(BuildContext context, Uri mapaPreferido) async {
    final coords = await _resolverCoordenadasSeNecessario();
    final params = coords != null
        ? {'ll': '${coords.lat},${coords.lng}', 'navigate': 'yes'}
        : {'q': _consulta, 'navigate': 'yes'};
    final universal = Uri.https('waze.com', '/ul', params);
    final nativo = coords != null
        ? Uri(
            scheme: 'waze',
            host: '',
            query: 'll=${coords.lat},${coords.lng}&navigate=yes',
          )
        : Uri(
            scheme: 'waze',
            host: '',
            query: 'q=${Uri.encodeComponent(_consulta)}&navigate=yes',
          );
    await _lancarComFallback(
      context,
      universal,
      mapaPreferido,
      modoPrimario: LaunchMode.externalNonBrowserApplication,
      fallbackSecundario: nativo,
    );
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: _consulta.trim().isEmpty ? null : () => _abrir(context),
    borderRadius: BorderRadius.circular(8),
    child: child,
  );
}
