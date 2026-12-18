import Flutter
import Testing
import UIKit
@testable import Runner

struct RunnerTests {

  @Test func chaCafeDoRejeitaChattanoogaPorPaisEPalavraInteira() {
    let chattanooga = MapKitCandidateInput(
      index: 0,
      name: "Aeroporto Metropolitano Chattanooga",
      address: "1001 Airport Rd, Unit 14, Chattanooga TN 37421, United States",
      thoroughfare: "Airport Rd",
      subThoroughfare: "1001",
      postalCode: "37421",
      isoCountryCode: "US",
      country: "United States",
      latitude: 35.0353,
      longitude: -85.2038,
      pointOfInterestCategory: "MKPOICategoryAirport"
    )

    let evalComPais = MapKitPlaceScorer.evaluate(
      candidates: [chattanooga],
      expectedName: "Cha Cafe Do",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!evalComPais.confident)
    #expect(evalComPais.discardReason == "pais_divergente")

    let evalSemPais = MapKitPlaceScorer.evaluate(
      candidates: [chattanooga],
      expectedName: "Cha Cafe Do",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: nil,
        expectedCategory: "gastronomia"
      )
    )
    #expect(!evalSemPais.confident)
    #expect(evalSemPais.best?.nameMatched == false)
  }

  @Test func flippersShibuyaResolveComAltaConfianca() {
    let flippers = MapKitCandidateInput(
      index: 0,
      name: "Flipper's",
      address: "150-0041, 東京都 渋谷区, 神南1丁目15-5 神南プラザビル1F, 日本",
      thoroughfare: "神南1丁目",
      subThoroughfare: "15-5",
      postalCode: "150-0041",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6626,
      longitude: 139.7007,
      pointOfInterestCategory: "MKPOICategoryCafe"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [flippers],
      expectedName: "Flipper's",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(eval.confident)
    #expect(eval.best?.nameMatched == true)
    #expect((eval.best?.score ?? 0) >= 0.7)
  }

  @Test func abcMartComDuasUnidadesProximasPedeConfirmacao() {
    let filialA = MapKitCandidateInput(
      index: 0,
      name: "ABC-Mart Grand Stage",
      address: "150-0042, 東京都 渋谷区, 宇田川町28-6",
      thoroughfare: "宇田川町",
      subThoroughfare: "28-6",
      postalCode: "150-0042",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6602,
      longitude: 139.6989,
      pointOfInterestCategory: "MKPOICategoryStore"
    )
    let filialB = MapKitCandidateInput(
      index: 1,
      name: "ABC-Mart Shibuya",
      address: "150-0041, 東京都 渋谷区, 神南1丁目20-15",
      thoroughfare: "神南1丁目",
      subThoroughfare: "20-15",
      postalCode: "150-0041",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6615,
      longitude: 139.7001,
      pointOfInterestCategory: "MKPOICategoryStore"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [filialA, filialB],
      expectedName: "ABC-Mart",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "compras"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "baixa_confianca")
    #expect(eval.candidates.count == 2)
  }

  @Test func hakataFuryuSemNumeroOuCepEhDescartado() {
    let semNumero = MapKitCandidateInput(
      index: 0,
      name: "Hakata Furyu",
      address: "Shibuya-ku, Tokyo, Japan",
      thoroughfare: "",
      subThoroughfare: "",
      postalCode: "",
      isoCountryCode: "JP",
      country: "Japan",
      latitude: 35.6595,
      longitude: 139.7004,
      pointOfInterestCategory: "MKPOICategoryRestaurant"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [semNumero],
      expectedName: "Hakata Furyu",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "sem_numero_ou_cep")
  }

  @Test func distanciaAcimaDoLimiteNaoConfiaEmOutraCidade() {
    let osakaItem = MapKitCandidateInput(
      index: 0,
      name: "Namba Cafe",
      address: "542-0076, 大阪府 大阪市中央区, 難波1丁目5-1",
      thoroughfare: "難波1丁目",
      subThoroughfare: "5-1",
      postalCode: "542-0076",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 34.6669,
      longitude: 135.5013,
      pointOfInterestCategory: "MKPOICategoryCafe"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [osakaItem],
      expectedName: "Namba Cafe",
      anchor: MapKitAnchorInput(
        latitude: 35.6595,
        longitude: 139.7004,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia"
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "distancia_acima_limite")
  }

  @Test func gpsParaAncoraDePaisUsaMesmoPaisEIgnoraOutroPais() {
    #expect(
      MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: true,
        distanceKm: 220.0
      )
    )
    #expect(
      !MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "BR",
        anchorIso: "JP",
        isCountryOnlyAnchor: true,
        distanceKm: 18500.0
      )
    )
    #expect(
      !MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: false,
        distanceKm: 400.0
      )
    )
    #expect(
      MapKitPlaceScorer.shouldUseGpsForAnchor(
        gpsIso: "JP",
        anchorIso: "JP",
        isCountryOnlyAnchor: false,
        distanceKm: 12.0
      )
    )
  }

  @Test func sensojiComDoisCandidatosNoMesmoCepEProximosConfirma() {
    let temploA = MapKitCandidateInput(
      index: 0,
      name: "Senso-ji",
      address: "111-0032, 東京都 台東区, 浅草2丁目3-1",
      thoroughfare: "浅草2丁目",
      subThoroughfare: "3-1",
      postalCode: "111-0032",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.71476,
      longitude: 139.79665,
      pointOfInterestCategory: "MKPOICategoryLandmark"
    )
    let temploB = MapKitCandidateInput(
      index: 1,
      name: "Senso-ji Temple",
      address: "111-0032, 東京都 台東区, 浅草2丁目3-1",
      thoroughfare: "浅草2丁目",
      subThoroughfare: "3-1",
      postalCode: "111-0032",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.71420,
      longitude: 139.79640,
      pointOfInterestCategory: "MKPOICategoryLandmark"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [temploA, temploB],
      expectedName: "Senso-ji",
      anchor: MapKitAnchorInput(
        latitude: 35.7147,
        longitude: 139.7966,
        expectedCountryIso: "JP",
        expectedCategory: "atracao",
        hasBranchHint: false
      )
    )
    #expect(eval.confident)
    #expect(!eval.isMultiBranch)
  }

  @Test func redeSemPistaDeFilialNaoAutoConfirmaMesmoComMargem() {
    let filialPerto = MapKitCandidateInput(
      index: 0,
      name: "Daimaru",
      address: "100-6701, 東京都 千代田区, 丸の内1丁目9-1",
      thoroughfare: "丸の内1丁目",
      subThoroughfare: "9-1",
      postalCode: "100-6701",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6812,
      longitude: 139.7681,
      pointOfInterestCategory: "MKPOICategoryStore"
    )
    let filialLonge = MapKitCandidateInput(
      index: 1,
      name: "Daimaru",
      address: "542-8501, 大阪府 大阪市中央区, 心斎橋筋1丁目7-1",
      thoroughfare: "心斎橋筋1丁目",
      subThoroughfare: "7-1",
      postalCode: "542-8501",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 34.6736,
      longitude: 135.5008,
      pointOfInterestCategory: "MKPOICategoryStore"
    )

    let evalSemPista = MapKitPlaceScorer.evaluate(
      candidates: [filialPerto, filialLonge],
      expectedName: "Daimaru",
      anchor: MapKitAnchorInput(
        latitude: 35.6812,
        longitude: 139.7681,
        expectedCountryIso: "JP",
        expectedCategory: "compras",
        hasBranchHint: false
      )
    )
    #expect(!evalSemPista.confident)
    #expect(evalSemPista.isMultiBranch)
    #expect(evalSemPista.discardReason == "baixa_confianca")
  }

  @Test func kappabashiNaoConfirmaHotelQuandoCategoriaNaoEhHospedagem() {
    let hotel = MapKitCandidateInput(
      index: 0,
      name: "KOKO HOTEL Residence Asakusa Kappabashi",
      address: "111-0035, 東京都 台東区, 西浅草3丁目24-6",
      thoroughfare: "西浅草3丁目",
      subThoroughfare: "24-6",
      postalCode: "111-0035",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.7152,
      longitude: 139.7891,
      pointOfInterestCategory: "MKPOICategoryHotel"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [hotel],
      expectedName: "Kappabashi",
      anchor: MapKitAnchorInput(
        latitude: 35.7147,
        longitude: 139.7966,
        expectedCountryIso: "JP",
        expectedCategory: "compras",
        hasBranchHint: false
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "categoria_incompativel")
  }

  @Test func kappabashiNaoConfirmaRestauranteOuEscolaQuandoCategoriaEhAtracaoOuCompras() {
    let restaurante = MapKitCandidateInput(
      index: 0,
      name: "Bamiyan Asakusa Kappabashi-Shop",
      address: "111-0035, 東京都 台東区, 西浅草2丁目14-1",
      thoroughfare: "西浅草2丁目",
      subThoroughfare: "14-1",
      postalCode: "111-0035",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.7145,
      longitude: 139.7889,
      pointOfInterestCategory: "MKPOICategoryRestaurant"
    )
    let escola = MapKitCandidateInput(
      index: 1,
      name: "Kappabashi Learning Center",
      address: "111-0035, 東京都 台東区, 西浅草3丁目25",
      thoroughfare: "西浅草3丁目",
      subThoroughfare: "25",
      postalCode: "111-0035",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.7158,
      longitude: 139.7892,
      pointOfInterestCategory: "MKPOICategorySchool"
    )

    let evalRestaurante = MapKitPlaceScorer.evaluate(
      candidates: [restaurante],
      expectedName: "Kappabashi",
      anchor: MapKitAnchorInput(
        latitude: 35.7147,
        longitude: 139.7966,
        expectedCountryIso: "JP",
        expectedCategory: "atracao",
        hasBranchHint: false
      )
    )
    #expect(!evalRestaurante.confident)
    #expect(evalRestaurante.discardReason == "categoria_incompativel")

    let evalEscola = MapKitPlaceScorer.evaluate(
      candidates: [escola],
      expectedName: "Kappabashi",
      anchor: MapKitAnchorInput(
        latitude: 35.7147,
        longitude: 139.7966,
        expectedCountryIso: "JP",
        expectedCategory: "compras",
        hasBranchHint: false
      )
    )
    #expect(!evalEscola.confident)
    #expect(evalEscola.discardReason == "categoria_incompativel")
  }

  @Test func cafe82OsakaNaoConfirmaCafeGenericoEmOsaka() {
    let cafeGenerico = MapKitCandidateInput(
      index: 0,
      name: "OSAKA JIGRI DOHORI SAJH RAJA&CAFE",
      address: "542-0083, Osaka, Chuo-ku, Higashishinsaibashi",
      thoroughfare: "Higashishinsaibashi",
      subThoroughfare: "1-2-3",
      postalCode: "542-0083",
      isoCountryCode: "JP",
      country: "Japan",
      latitude: 34.6725,
      longitude: 135.5023,
      pointOfInterestCategory: "MKPOICategoryCafe"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [cafeGenerico],
      expectedName: "Cafe+82 Osaka",
      anchor: MapKitAnchorInput(
        latitude: 34.6725,
        longitude: 135.5023,
        expectedCountryIso: "JP",
        expectedCategory: "gastronomia",
        hasBranchHint: false
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "nome_divergente")
    #expect(eval.best?.nameMatched == false)
  }

  @Test func temploUnicoComAnexoConfirmaEntidadePrincipal() {
    let gaien = MapKitCandidateInput(
      index: 0,
      name: "Meiji Jingu Gaien",
      address: "160-0013, 東京都 新宿区, 霞ヶ丘町1-1, 日本",
      thoroughfare: "霞ヶ丘町",
      subThoroughfare: "1-1",
      postalCode: "160-0013",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6762,
      longitude: 139.7175,
      pointOfInterestCategory: "MKPOICategoryPark"
    )
    let jingu = MapKitCandidateInput(
      index: 1,
      name: "Meiji Jingu",
      address: "151-8557, 東京都 渋谷区, 代々木神園町1-1, 日本",
      thoroughfare: "代々木神園町",
      subThoroughfare: "1-1",
      postalCode: "151-8557",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6764,
      longitude: 139.6993,
      pointOfInterestCategory: "MKPOICategoryLandmark"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [gaien, jingu],
      expectedName: "Meiji Shrine",
      anchor: MapKitAnchorInput(
        latitude: 35.6762,
        longitude: 139.7150,
        expectedCountryIso: "JP",
        expectedCategory: "atracao",
        hasBranchHint: false,
        isChain: false
      )
    )
    #expect(eval.confident)
    #expect(!eval.isMultiBranch)
    #expect(eval.best?.name == "Meiji Jingu")
  }

  @Test func atracaoGenericaNaoConfirmaTemploErradoSoPorTipoDeLugar() {
    let outroSantuario = MapKitCandidateInput(
      index: 0,
      name: "Tokyo Shrine",
      address: "100-0001, 東京都 千代田区, 千代田1-1, 日本",
      thoroughfare: "千代田",
      subThoroughfare: "1-1",
      postalCode: "100-0001",
      isoCountryCode: "JP",
      country: "日本",
      latitude: 35.6850,
      longitude: 139.7528,
      pointOfInterestCategory: "MKPOICategoryLandmark"
    )

    let eval = MapKitPlaceScorer.evaluate(
      candidates: [outroSantuario],
      expectedName: "Meiji Shrine",
      anchor: MapKitAnchorInput(
        latitude: 35.6850,
        longitude: 139.7528,
        expectedCountryIso: "JP",
        expectedCategory: "atracao",
        hasBranchHint: false,
        isChain: false
      )
    )
    #expect(!eval.confident)
    #expect(eval.discardReason == "nome_divergente")
    #expect(eval.best?.nameMatched == false)
  }
}
