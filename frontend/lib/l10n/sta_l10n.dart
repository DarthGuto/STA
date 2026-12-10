import 'package:flutter/widgets.dart';

/// Suporte automático ao idioma do sistema (pt, en, es, fr, de).
class StaL10n {
  final Locale locale;

  const StaL10n(this.locale);

  static const List<Locale> supportedLocales = [
    Locale('pt'),
    Locale('en'),
    Locale('es'),
    Locale('fr'),
    Locale('de'),
  ];

  static Locale resolveLocale(
    Locale? deviceLocale,
    Iterable<Locale> supported,
  ) {
    final code = deviceLocale?.languageCode.toLowerCase();
    for (final loc in supported) {
      if (loc.languageCode == code) return loc;
    }
    return const Locale('pt');
  }

  static StaL10n of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('pt');
    return StaL10n(locale);
  }

  String get lang => locale.languageCode.toLowerCase();

  String t(
    String pt, {
    required String en,
    required String es,
    String? fr,
    String? de,
  }) => switch (lang) {
    'en' => en,
    'es' => es,
    'fr' => fr ?? en,
    'de' => de ?? en,
    _ => pt,
  };

  String get saudacao => t(
    'Olá, viajante',
    en: 'Hello, traveler',
    es: 'Hola, viajero',
    fr: 'Bonjour, voyageur',
    de: 'Hallo, Reisender',
  );

  String saudacaoComNome(String? primeiroNome) {
    final nome = primeiroNome?.trim();
    if (nome == null || nome.isEmpty) return saudacao;
    return t(
      'Olá, $nome',
      en: 'Hello, $nome',
      es: 'Hola, $nome',
      fr: 'Bonjour, $nome',
      de: 'Hallo, $nome',
    );
  }

  String get seusRoteiros => t(
    'Seus roteiros',
    en: 'Your itineraries',
    es: 'Tus itinerarios',
    fr: 'Vos itinéraires',
    de: 'Deine Reisepläne',
  );

  String get itensSalvos => t(
    'Itens salvos',
    en: 'Saved items',
    es: 'Ítems guardados',
    fr: 'Éléments enregistrés',
    de: 'Gespeicherte Orte',
  );

  String get vireACarta => t(
    'Vire a carta',
    en: 'Flip the card',
    es: 'Voltea la tarjeta',
    fr: 'Retournez la carte',
    de: 'Karte umdrehen',
  );

  String get novoRoteiro => t(
    'roteiro',
    en: 'itinerary',
    es: 'itinerario',
    fr: 'itinéraire',
    de: 'Reiseplan',
  );

  String get novoItemSalvo => t(
    'Salvar item',
    en: 'Save item',
    es: 'Guardar ítem',
    fr: 'Enregistrer',
    de: 'Speichern',
  );

  String get incluirItem => t(
    'Incluir item',
    en: 'Include item',
    es: 'Incluir ítem',
    fr: 'Ajouter un lieu',
    de: 'Ort hinzufügen',
  );

  String get adicionarSelecionados => t(
    'Adicionar ao roteiro',
    en: 'Add to itinerary',
    es: 'Añadir al itinerario',
    fr: 'Ajouter au voyage',
    de: 'Zur Reise hinzufügen',
  );

  String get cancelar => t(
    'Cancelar',
    en: 'Cancel',
    es: 'Cancelar',
    fr: 'Annuler',
    de: 'Abbrechen',
  );

  String get criarRoteiro => t(
    'Criar roteiro',
    en: 'Create itinerary',
    es: 'Crear itinerario',
    fr: 'Créer un itinéraire',
    de: 'Reise erstellen',
  );

  String get nenhumRoteiroAtivo => t(
    'Nenhum roteiro ativo no baralho',
    en: 'No active itinerary in the deck',
    es: 'No hay itinerarios activos en el mazo',
    fr: 'Aucun itinéraire actif',
    de: 'Kein aktiver Reiseplan',
  );
}
