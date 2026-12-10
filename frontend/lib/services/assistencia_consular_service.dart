import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ContatoConsular {
  final String pais;
  final String orgao;
  final String cidade;
  final String telefonePlantao;
  final String? whatsapp;
  final String? telefoneGeral;
  final String? endereco;
  final String? observacao;
  final List<String> palavrasChave;

  const ContatoConsular({
    required this.pais,
    required this.orgao,
    required this.cidade,
    required this.telefonePlantao,
    this.whatsapp,
    this.telefoneGeral,
    this.endereco,
    this.observacao,
    required this.palavrasChave,
  });
}

/// Base embutida offline de contatos consulares e plantões de emergência
/// brasileiros no exterior (3.16), com detecção automática pelo destino.
class AssistenciaConsularService {
  AssistenciaConsularService._();

  static final AssistenciaConsularService instance =
      AssistenciaConsularService._();

  static const ContatoConsular plantaoItamaraty = ContatoConsular(
    pais: 'Exterior (Plantão Central)',
    orgao: 'Núcleo de Assistência a Brasileiros — Itamaraty',
    cidade: 'Brasília (atendimento global 24h)',
    telefonePlantao: '+5561982600610',
    whatsapp: '+5561982600610',
    observacao:
        'Canal oficial 24h do Ministério das Relações Exteriores para emergências no exterior.',
    palavrasChave: [],
  );

  static const List<ContatoConsular> _base = [
    ContatoConsular(
      pais: 'Japão',
      orgao: 'Consulado-Geral do Brasil em Tóquio',
      cidade: 'Tóquio',
      telefonePlantao: '+819049669412',
      whatsapp: '+819049669412',
      telefoneGeral: '+81354885451',
      endereco: '2-11-12 Kita-Aoyama, Minato-ku, Tokyo',
      observacao: 'Plantão exclusivo para emergências (passaporte, detenção, acidente).',
      palavrasChave: [
        'japao',
        'japan',
        'toquio',
        'tokyo',
        'quioto',
        'kyoto',
        'osaka',
        'nara',
        'hiroshima',
        'sapporo',
        'hokkaido',
        'fukuoka',
        'okinawa',
        'yokohama',
        'shinjuku',
        'shibuya',
      ],
    ),
    ContatoConsular(
      pais: 'Japão',
      orgao: 'Consulado-Geral do Brasil em Nagoia',
      cidade: 'Nagoia',
      telefonePlantao: '+819041145753',
      whatsapp: '+819041145753',
      telefoneGeral: '+81522221077',
      endereco: '1-10-29 Shirakawa, Naka-ku, Nagoya',
      palavrasChave: ['nagoia', 'nagoya', 'aichi', 'gifu', 'mie'],
    ),
    ContatoConsular(
      pais: 'Japão',
      orgao: 'Consulado-Geral do Brasil em Hamamatsu',
      cidade: 'Hamamatsu',
      telefonePlantao: '+819086776114',
      telefoneGeral: '+81534508191',
      palavrasChave: ['hamamatsu', 'shizuoka'],
    ),
    ContatoConsular(
      pais: 'Estados Unidos',
      orgao: 'Consulado-Geral do Brasil em Nova York',
      cidade: 'Nova York',
      telefonePlantao: '+19178152548',
      whatsapp: '+19178152548',
      telefoneGeral: '+19177777777',
      palavrasChave: [
        'eua',
        'usa',
        'estados unidos',
        'united states',
        'nova york',
        'new york',
        'manhattan',
        'boston',
        'chicago',
        'washington',
        'miami',
        'orlando',
        'los angeles',
        'california',
        'san francisco',
        'las vegas',
      ],
    ),
    ContatoConsular(
      pais: 'Estados Unidos',
      orgao: 'Consulado-Geral do Brasil em Miami',
      cidade: 'Miami',
      telefonePlantao: '+13058016201',
      whatsapp: '+13058016201',
      palavrasChave: ['miami', 'orlando', 'florida', 'tampa'],
    ),
    ContatoConsular(
      pais: 'Portugal',
      orgao: 'Consulado-Geral do Brasil em Lisboa',
      cidade: 'Lisboa',
      telefonePlantao: '+351962520581',
      whatsapp: '+351962520581',
      telefoneGeral: '+351211386000',
      palavrasChave: [
        'portugal',
        'lisboa',
        'lisbon',
        'sintra',
        'cascais',
        'algarve',
        'faro',
        'coimbra',
      ],
    ),
    ContatoConsular(
      pais: 'Portugal',
      orgao: 'Consulado-Geral do Brasil no Porto',
      cidade: 'Porto',
      telefonePlantao: '+351910190903',
      telefoneGeral: '+351226084070',
      palavrasChave: ['porto', 'braga', 'guimaraes'],
    ),
    ContatoConsular(
      pais: 'Espanha',
      orgao: 'Consulado-Geral do Brasil em Madri',
      cidade: 'Madri',
      telefonePlantao: '+34650949940',
      whatsapp: '+34650949940',
      telefoneGeral: '+34917021220',
      palavrasChave: [
        'espanha',
        'spain',
        'madri',
        'madrid',
        'sevilla',
        'sevilha',
        'granada',
        'toledo',
      ],
    ),
    ContatoConsular(
      pais: 'Espanha',
      orgao: 'Consulado-Geral do Brasil em Barcelona',
      cidade: 'Barcelona',
      telefonePlantao: '+34659077544',
      whatsapp: '+34659077544',
      telefoneGeral: '+34934882288',
      palavrasChave: ['barcelona', 'valencia', 'palma', 'ibiza', 'catalunha'],
    ),
    ContatoConsular(
      pais: 'Itália',
      orgao: 'Consulado-Geral do Brasil em Roma',
      cidade: 'Roma',
      telefonePlantao: '+393331185081',
      whatsapp: '+393331185081',
      telefoneGeral: '+39066889661',
      palavrasChave: [
        'italia',
        'italy',
        'roma',
        'rome',
        'napoles',
        'napoli',
        'florenca',
        'firenze',
        'siena',
      ],
    ),
    ContatoConsular(
      pais: 'Itália',
      orgao: 'Consulado-Geral do Brasil em Milão',
      cidade: 'Milão',
      telefonePlantao: '+393357713067',
      telefoneGeral: '+39027771071',
      palavrasChave: [
        'milao',
        'milano',
        'milan',
        'veneza',
        'venezia',
        'venice',
        'verona',
        'turim',
        'torino',
        'bolonha',
      ],
    ),
    ContatoConsular(
      pais: 'França',
      orgao: 'Consulado-Geral do Brasil em Paris',
      cidade: 'Paris',
      telefonePlantao: '+33680123234',
      whatsapp: '+33680123234',
      telefoneGeral: '+33145616300',
      palavrasChave: [
        'franca',
        'france',
        'paris',
        'nice',
        'lyon',
        'marselha',
        'marseille',
        'bordeaux',
      ],
    ),
    ContatoConsular(
      pais: 'Reino Unido',
      orgao: 'Consulado-Geral do Brasil em Londres',
      cidade: 'Londres',
      telefonePlantao: '+447714494688',
      whatsapp: '+447714494688',
      telefoneGeral: '+442077474500',
      palavrasChave: [
        'reino unido',
        'uk',
        'inglaterra',
        'england',
        'londres',
        'london',
        'edimburgo',
        'edinburgh',
        'escocia',
        'manchester',
      ],
    ),
    ContatoConsular(
      pais: 'Alemanha',
      orgao: 'Embaixada do Brasil em Berlim',
      cidade: 'Berlim',
      telefonePlantao: '+491732419752',
      telefoneGeral: '+4930726280',
      palavrasChave: [
        'alemanha',
        'germany',
        'berlim',
        'berlin',
        'hamburgo',
        'frankfurt',
        'munique',
        'munich',
      ],
    ),
    ContatoConsular(
      pais: 'Áustria',
      orgao: 'Embaixada do Brasil em Viena',
      cidade: 'Viena',
      telefonePlantao: '+436764071070',
      telefoneGeral: '+4315120631',
      palavrasChave: ['austria', 'viena', 'vienna', 'salzburgo', 'salzburg'],
    ),
    ContatoConsular(
      pais: 'Eslovênia',
      orgao: 'Embaixada do Brasil em Liubliana',
      cidade: 'Liubliana',
      telefonePlantao: '+38641664187',
      telefoneGeral: '+38612000330',
      palavrasChave: ['eslovenia', 'slovenia', 'liubliana', 'ljubljana'],
    ),
    ContatoConsular(
      pais: 'Croácia',
      orgao: 'Embaixada do Brasil em Zagreb',
      cidade: 'Zagreb',
      telefonePlantao: '+385989872245',
      telefoneGeral: '+38514002200',
      palavrasChave: ['croacia', 'croatia', 'zagreb', 'dubrovnik', 'split'],
    ),
    ContatoConsular(
      pais: 'Eslováquia',
      orgao: 'Embaixada do Brasil em Bratislava',
      cidade: 'Bratislava',
      telefonePlantao: '+421903766451',
      telefoneGeral: '+421257101900',
      palavrasChave: ['eslovaquia', 'slovakia', 'bratislava'],
    ),
    ContatoConsular(
      pais: 'Argentina',
      orgao: 'Consulado-Geral do Brasil em Buenos Aires',
      cidade: 'Buenos Aires',
      telefonePlantao: '+5491141999668',
      whatsapp: '+5491141999668',
      telefoneGeral: '+541145156500',
      palavrasChave: [
        'argentina',
        'buenos aires',
        'bariloche',
        'mendoza',
        'ushuaia',
        'cordoba',
      ],
    ),
    ContatoConsular(
      pais: 'Chile',
      orgao: 'Consulado-Geral do Brasil em Santiago',
      cidade: 'Santiago',
      telefonePlantao: '+56993244055',
      whatsapp: '+56993244055',
      telefoneGeral: '+56228205800',
      palavrasChave: ['chile', 'santiago', 'atacama', 'patagonia', 'valparaiso'],
    ),
    ContatoConsular(
      pais: 'Uruguai',
      orgao: 'Consulado-Geral do Brasil em Montevidéu',
      cidade: 'Montevidéu',
      telefonePlantao: '+59899669630',
      whatsapp: '+59899669630',
      telefoneGeral: '+59827072119',
      palavrasChave: ['uruguai', 'uruguay', 'montevideu', 'montevideo', 'punta del este'],
    ),
    ContatoConsular(
      pais: 'México',
      orgao: 'Consulado-Geral do Brasil na Cidade do México',
      cidade: 'Cidade do México',
      telefonePlantao: '+525537327079',
      whatsapp: '+525537327079',
      telefoneGeral: '+525541603953',
      palavrasChave: ['mexico', 'cidade do mexico', 'cancun', 'playa del carmen', 'tulum'],
    ),
    ContatoConsular(
      pais: 'Canadá',
      orgao: 'Consulado-Geral do Brasil em Toronto',
      cidade: 'Toronto',
      telefonePlantao: '+14168436996',
      whatsapp: '+14168436996',
      telefoneGeral: '+14169222503',
      palavrasChave: ['canada', 'toronto', 'montreal', 'vancouver', 'ottawa', 'quebec'],
    ),
    ContatoConsular(
      pais: 'Austrália',
      orgao: 'Consulado-Geral do Brasil em Sydney',
      cidade: 'Sydney',
      telefonePlantao: '+61401390300',
      whatsapp: '+61401390300',
      telefoneGeral: '+61292674414',
      palavrasChave: ['australia', 'sydney', 'melbourne', 'brisbane', 'perth'],
    ),
    ContatoConsular(
      pais: 'Tailândia',
      orgao: 'Embaixada do Brasil em Bangkok',
      cidade: 'Bangkok',
      telefonePlantao: '+66818344061',
      telefoneGeral: '+6626798567',
      palavrasChave: ['tailandia', 'thailand', 'bangkok', 'phuket', 'chiang mai', 'th'],
    ),
    ContatoConsular(
      pais: 'Suíça',
      orgao: 'Consulado-Geral do Brasil em Zurique',
      cidade: 'Zurique',
      telefonePlantao: '+41793481794',
      telefoneGeral: '+41442069020',
      palavrasChave: ['suica', 'switzerland', 'zurique', 'zurich', 'genebra', 'geneva', 'basileia', 'berna', 'ch'],
    ),
    ContatoConsular(
      pais: 'Países Baixos',
      orgao: 'Consulado-Geral do Brasil em Amsterdã',
      cidade: 'Amsterdã',
      telefonePlantao: '+31646284511',
      telefoneGeral: '+31202382820',
      palavrasChave: ['holanda', 'paises baixos', 'netherlands', 'amsterda', 'amsterdam', 'roterda', 'haia', 'nl'],
    ),
    ContatoConsular(
      pais: 'Bélgica',
      orgao: 'Consulado-Geral do Brasil em Bruxelas',
      cidade: 'Bruxelas',
      telefonePlantao: '+32475290865',
      telefoneGeral: '+3226402015',
      palavrasChave: ['belgica', 'belgium', 'bruxelas', 'brussels', 'bruges', 'antuerpia', 'be'],
    ),
    ContatoConsular(
      pais: 'Irlanda',
      orgao: 'Embaixada do Brasil em Dublin',
      cidade: 'Dublin',
      telefonePlantao: '+353879771968',
      telefoneGeral: '+35314756000',
      palavrasChave: ['irlanda', 'ireland', 'dublin', 'cork', 'galway', 'ie'],
    ),
    ContatoConsular(
      pais: 'Grécia',
      orgao: 'Embaixada do Brasil em Atenas',
      cidade: 'Atenas',
      telefonePlantao: '+306948085940',
      telefoneGeral: '+302107213039',
      palavrasChave: ['grecia', 'greece', 'atenas', 'athens', 'santorini', 'mykonos', 'creta', 'gr'],
    ),
    ContatoConsular(
      pais: 'República Tcheca',
      orgao: 'Embaixada do Brasil em Praga',
      cidade: 'Praga',
      telefonePlantao: '+420731191944',
      telefoneGeral: '+420224321910',
      palavrasChave: ['republica tcheca', 'tchequia', 'czechia', 'praga', 'prague', 'cz'],
    ),
    ContatoConsular(
      pais: 'Hungria',
      orgao: 'Embaixada do Brasil em Budapeste',
      cidade: 'Budapeste',
      telefonePlantao: '+36302221928',
      telefoneGeral: '+3613510060',
      palavrasChave: ['hungria', 'hungary', 'budapeste', 'budapest', 'hu'],
    ),
    ContatoConsular(
      pais: 'Polônia',
      orgao: 'Embaixada do Brasil em Varsóvia',
      cidade: 'Varsóvia',
      telefonePlantao: '+48601207512',
      telefoneGeral: '+48226174800',
      palavrasChave: ['polonia', 'poland', 'varsovia', 'warsaw', 'cracovia', 'krakow', 'pl'],
    ),
    ContatoConsular(
      pais: 'Turquia',
      orgao: 'Consulado-Geral do Brasil em Istambul',
      cidade: 'Istambul',
      telefonePlantao: '+905336222923',
      telefoneGeral: '+902122520013',
      palavrasChave: ['turquia', 'turkey', 'turkiye', 'istambul', 'istanbul', 'capadocia', 'ancora', 'tr'],
    ),
    ContatoConsular(
      pais: 'Emirados Árabes Unidos',
      orgao: 'Embaixada do Brasil em Abu Dhabi',
      cidade: 'Abu Dhabi / Dubai',
      telefonePlantao: '+971506684546',
      telefoneGeral: '+97126320606',
      palavrasChave: ['emirados', 'uae', 'dubai', 'abu dhabi', 'ae'],
    ),
    ContatoConsular(
      pais: 'Coreia do Sul',
      orgao: 'Embaixada do Brasil em Seul',
      cidade: 'Seul',
      telefonePlantao: '+821087070900',
      telefoneGeral: '+8227384970',
      palavrasChave: ['coreia', 'korea', 'seul', 'seoul', 'busan', 'kr'],
    ),
    ContatoConsular(
      pais: 'China',
      orgao: 'Consulado-Geral do Brasil em Xangai',
      cidade: 'Xangai',
      telefonePlantao: '+8613601606024',
      telefoneGeral: '+862164370110',
      palavrasChave: ['china', 'xangai', 'shanghai', 'pequim', 'beijing', 'hong kong', 'cantao', 'cn'],
    ),
    ContatoConsular(
      pais: 'Singapura',
      orgao: 'Embaixada do Brasil em Singapura',
      cidade: 'Singapura',
      telefonePlantao: '+6596326130',
      telefoneGeral: '+6566039360',
      palavrasChave: ['singapura', 'cingapura', 'singapore', 'sg'],
    ),
    ContatoConsular(
      pais: 'África do Sul',
      orgao: 'Consulado-Geral do Brasil na Cidade do Cabo',
      cidade: 'Cidade do Cabo',
      telefonePlantao: '+27824614845',
      telefoneGeral: '+27214214040',
      palavrasChave: ['africa do sul', 'south africa', 'cidade do cabo', 'cape town', 'joanesburgo', 'johannesburg', 'za'],
    ),
    ContatoConsular(
      pais: 'Marrocos',
      orgao: 'Embaixada do Brasil em Rabat',
      cidade: 'Rabat / Marrakech',
      telefonePlantao: '+212661180550',
      telefoneGeral: '+212537758392',
      palavrasChave: ['marrocos', 'morocco', 'marrakech', 'casablanca', 'rabat', 'fez', 'ma'],
    ),
    ContatoConsular(
      pais: 'Colômbia',
      orgao: 'Embaixada do Brasil em Bogotá',
      cidade: 'Bogotá',
      telefonePlantao: '+573102483328',
      telefoneGeral: '+576012180800',
      palavrasChave: ['colombia', 'bogota', 'cartagena', 'medellin', 'san andres', 'co'],
    ),
    ContatoConsular(
      pais: 'Peru',
      orgao: 'Embaixada do Brasil em Lima',
      cidade: 'Lima / Cusco',
      telefonePlantao: '+51999748999',
      telefoneGeral: '+5115120830',
      palavrasChave: ['peru', 'lima', 'cusco', 'machu picchu', 'arequipa', 'pe'],
    ),
    ContatoConsular(
      pais: 'Paraguai',
      orgao: 'Consulado-Geral do Brasil em Assunção',
      cidade: 'Assunção',
      telefonePlantao: '+595981432891',
      telefoneGeral: '+595212484000',
      palavrasChave: ['paraguai', 'paraguay', 'assuncao', 'ciudad del este', 'py'],
    ),
    ContatoConsular(
      pais: 'Nova Zelândia',
      orgao: 'Embaixada do Brasil em Wellington',
      cidade: 'Wellington / Auckland',
      telefonePlantao: '+64212480248',
      telefoneGeral: '+6444733516',
      palavrasChave: ['nova zelandia', 'new zealand', 'auckland', 'queenstown', 'wellington', 'nz'],
    ),
  ];

  static const MethodChannel _canalLocalizacao = MethodChannel(
    'sta/location_country',
  );

  List<ContatoConsular> get todasAsRepresentacoes {
    final lista = [..._base]..sort((a, b) {
        final cmpPais = _normalizar(a.pais).compareTo(_normalizar(b.pais));
        return cmpPais != 0 ? cmpPais : _normalizar(a.cidade).compareTo(_normalizar(b.cidade));
      });
    lista.add(plantaoItamaraty);
    return lista;
  }

  Future<({String? pais, String? iso})> obterPaisAtual() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return (pais: null, iso: null);
    }
    try {
      final resp = await _canalLocalizacao
          .invokeMapMethod<String, dynamic>('getCountry')
          .timeout(const Duration(seconds: 3));
      if (resp == null) return (pais: null, iso: null);
      final pais = resp['country']?.toString().trim();
      final iso = resp['isoCountryCode']?.toString().trim().toLowerCase();
      return (
        pais: pais != null && pais.isNotEmpty ? pais : null,
        iso: iso != null && iso.isNotEmpty ? iso : null,
      );
    } catch (_) {
      return (pais: null, iso: null);
    }
  }

  String _normalizar(String texto) => texto
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[áàâãä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[íìîï]'), 'i')
      .replaceAll(RegExp(r'[óòôõö]'), 'o')
      .replaceAll(RegExp(r'[úùûü]'), 'u')
      .replaceAll('ç', 'c');

  /// Detecta automaticamente os consulados brasileiros compatíveis com o destino
  /// do roteiro e/ou país atual por geolocalização.
  /// Sempre inclui o Plantão Central do Itamaraty ao final como garantia global.
  List<ContatoConsular> detectarParaDestino(
    String destino, {
    String? tituloFallback,
    String? paisGeolocalizacao,
    String? codigoPaisIso,
  }) {
    final encontrados = <ContatoConsular>[];
    final vistos = <String>{};

    void buscarPorTexto(String bruto, {String? iso}) {
      final textoLimpo = bruto.trim();
      final isoLimpo = iso?.trim().toLowerCase();
      if (textoLimpo.isEmpty && (isoLimpo == null || isoLimpo.isEmpty)) return;

      final partes = textoLimpo
          .split(RegExp(r'[,;/|\-→]+'))
          .map(_normalizar)
          .where((p) => p.isNotEmpty)
          .toList(growable: false);
      final textoCompleto = _normalizar(textoLimpo);

      for (final contato in _base) {
        final matchIso = isoLimpo != null &&
            isoLimpo.length == 2 &&
            contato.palavrasChave.contains(isoLimpo);
        final matchTexto = textoLimpo.isNotEmpty &&
            contato.palavrasChave.any(
              (kw) => kw.length > 2 &&
                  (partes.any((p) => p.contains(kw) || kw.contains(p)) ||
                      textoCompleto.contains(kw)),
            );
        if ((matchIso || matchTexto) && vistos.add(contato.orgao)) {
          encontrados.add(contato);
        }
      }
    }

    if (paisGeolocalizacao != null || codigoPaisIso != null) {
      buscarPorTexto(paisGeolocalizacao ?? '', iso: codigoPaisIso);
    }
    buscarPorTexto('${destino.trim()} ${tituloFallback?.trim() ?? ''}'.trim());

    encontrados.add(plantaoItamaraty);
    return encontrados;
  }
}
