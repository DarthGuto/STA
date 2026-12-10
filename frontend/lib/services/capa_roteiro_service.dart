import 'dart:convert';

import 'package:http/http.dart' as http;

class SugestaoCapaRoteiro {
  final String titulo;
  final String descricao;
  final String imageUrl;

  const SugestaoCapaRoteiro({
    required this.titulo,
    required this.descricao,
    required this.imageUrl,
  });
}

/// Busca fotos icônicas de destinos usando as APIs públicas da Wikipédia
/// (sem necessidade de chave de API).
class CapaRoteiroService {
  CapaRoteiroService._();

  static final CapaRoteiroService instance = CapaRoteiroService._();

  static const Map<String, String> _headers = {
    'Accept': 'application/json',
    'User-Agent': 'SimpleTripApp/1.0 (https://simpletrip.app)',
  };

  Future<List<SugestaoCapaRoteiro>> buscarImagens(String termo) async {
    final consulta = termo.trim();
    if (consulta.isEmpty) return const [];

    final resultados = <SugestaoCapaRoteiro>[];
    final urlsVistas = <String>{};

    Future<void> consultarHost(String host) async {
      final uri = Uri.https(host, '/w/api.php', {
        'action': 'query',
        'generator': 'search',
        'gsrsearch': consulta,
        'gsrlimit': '8',
        'prop': 'pageimages|extracts',
        'pithumbsize': '960',
        'piprop': 'thumbnail',
        'exintro': '1',
        'explaintext': '1',
        'exsentences': '1',
        'format': 'json',
        'origin': '*',
      });

      try {
        final response = await http
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 10));
        if (response.statusCode != 200) return;

        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) return;
        final query = decoded['query'];
        if (query is! Map<String, dynamic>) return;
        final pages = query['pages'];
        if (pages is! Map<String, dynamic>) return;

        final lista = pages.values
            .whereType<Map<String, dynamic>>()
            .toList(growable: false)
          ..sort(
            (a, b) => ((a['index'] as num?)?.toInt() ?? 999).compareTo(
              (b['index'] as num?)?.toInt() ?? 999,
            ),
          );

        for (final page in lista) {
          final thumb = page['thumbnail'];
          if (thumb is! Map<String, dynamic>) continue;
          final url = (thumb['source'] ?? '').toString().trim();
          if (url.isEmpty || !urlsVistas.add(url)) continue;

          final titulo = (page['title'] ?? '').toString().trim();
          final descricao = (page['extract'] ?? '').toString().trim();
          if (titulo.isEmpty) continue;

          resultados.add(
            SugestaoCapaRoteiro(
              titulo: titulo,
              descricao: descricao,
              imageUrl: url,
            ),
          );
        }
      } catch (_) {
        // Falha silenciosa em um idioma permite aproveitar o outro.
      }
    }

    await consultarHost('pt.wikipedia.org');
    if (resultados.length < 4) {
      await consultarHost('en.wikipedia.org');
    }

    return resultados;
  }
}
