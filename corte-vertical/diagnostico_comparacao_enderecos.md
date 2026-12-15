# Diagnóstico Comparativo de Recuperação de Endereços (STA)

**Data:** 2026-12-15\
**Escopo:** 18 prints únicos do Japão (excluindo os 2 testes avulsos do Brasil: `Bolo da Madre` e `O Paulistinha`)\
**Arquivos-base:**
1. `corte-vertical/gabarito_enderecos_padrao.json` (v2.2, consolidado com `src/EnderecosCorretosPorImagem.md`)
2. Log de telemetria `e177e8ae.json` / `sta_ocr_ia_2026-12-10T19-46-19.723458.json` (bateria 1 às `17:39 UTC` e bateria 2 às `19:19 UTC`)

---

## 1. Placar Geral (Bateria 2 — `2026-12-10T19:19+`)

- **Acertos exatos via MapKit (`confirmadoPorEvidencia`):** 8 locais (`Maguroya Kurogin`, `Matcha 587`, `Tokito`, `Kitan Hibiki`, `Hakata Furyu`, `Menchirashi`, `EDW Yellow`*, `Flipper's`).
  - *Nota sobre `EDW Yellow`: o endereço textual retornado (`150-0042, 東京都 渋谷区, 宇田川町26-5 育真ビルB1階`) bate 100% com o prédio real (`IKUSHIN PLAZA`), mas a coordenada de pinpoint no mapa (`IMG_3801.png`) caiu no prédio vizinho.*
- **Acerto no OCR/IA travado em `aConfirmar`:** 1 local (`Odori Takoyaki` — IA extraiu `1-7-24 Dotonbori, Chuo-ku, Osaka, Japan`, mas MapKit devolveu `nome_divergente` e rebaixou para `aConfirmar`).
- **Locais únicos com candidato certo em `baixa_confianca`:** 3 locais (`Meiji Shrine`, `Senso-ji`, `Kappabashi Kitchenware Town`).
- **Locais únicos não recuperados:** 6 locais (`Garlic Bar Nyonnyogo`, `HARD OFF Camera Kan (Kichijoji)`, `Cha Cafe Do`, `Loja da Kodak`, `Mod Tokyo`, `Kabe Uranai`), além de `Super Garlic Pasta` (o print mostra apenas o nome do prato, sem o nome do restaurante).
- **Multi-filiais sem unidade no print:** `ABC-MART`, `Don Quijote`, `Jyanpara`, `Sofmap`, `Geo Mobile`, `Mitsukoshi`, `Isetan`, `Takashimaya` e `Loft` ficaram em `aConfirmar`; `Daimaru`, `Tokyu Hands` e `Grenier Patisserie` travaram em uma unidade específica sem pista no print.

---

## 2. Comparação Item a Item (Bateria 2 vs. Gabarito v2.2)

| Print | Local(is) | Esperado (Gabarito) | Resultado no Log (19:19+) | Status | Causa / Observação |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `IMG_3600.PNG` (`print-03`) | `Maguroya Kurogin` | `2 Chome-11-1 Nipponbashi, Chuo Ward, Osaka, 542-0073` | `542-0073, Osaka Osaka, 11-1, Nippombashi 2-Chōme` | Acertou | Enriquecido pelo MapKit |
| `IMG_3600.PNG` (`print-03`) | `Kuromonmaru` | `Osaka, Japan` (sem endereço no print) | `aConfirmar` (`sem_numero_ou_cep`) | Correto | Sem pista suficiente para cravar endereço |
| `IMG_3600.PNG` (`print-03`) | `Matcha 587` | `2 Chome-6-9 Nipponbashi, Chuo Ward, Osaka, 542-0073` | `542-0073, Osaka Osaka, 6-9, Nippombashi 2-Chōme` | Acertou | Enriquecido pelo MapKit (`Matcha d'or 587`) |
| `IMG_3600.PNG` (`print-03`) | `Grenier Patisserie` | `multi_filial` em Osaka | `530-0017, 大阪府 大阪市, 角田町8-47 阪急グランドビル` | Parcial | Travou em 1 das 2 unidades sem pista |
| `IMG_3600.PNG` (`print-03`) | `Tokito` | `〒542-0066 Osaka, Chuo Ward, Kawarayamachi, 1-2-11` | `542-0066, Osaka Osaka, 2-11, Kawarayamachi 1-Chōme` | Acertou | Enriquecido pelo MapKit |
| `IMG_3600.PNG` (`print-03`) | `Kitan Hibiki` | `1 Chome-1-7 Namba, Chuo Ward, Osaka, 542-0076` | `542-0076, Osaka Osaka, 1-7, Namba 1-Chōme` | Acertou | Enriquecido pelo MapKit |
| `IMG_3599.PNG` (`print-04`) | `Garlic Bar Nyonnyogo` | `〒150-0047 Tokyo, Shibuya, Kamiyamacho, 7-8` | `aConfirmar` (`pais_divergente` -> Índia) | Falhou | IA deixou `cidade: null`; busca sem região foi para `IN` |
| `IMG_3598.PNG` (`print-05`) | `Super Garlic Pasta` | `Garlic Bar Nyonnyogo` (mesmo do print anterior) | `aConfirmar` (`sem_resultados`) | Esperado | Print cita só o prato, sem nome do restaurante |
| `IMG_3596.PNG` (`print-06`) | `Fujisan Glass` (11 itens) | `multi_filial` (11 pontos de venda possíveis) | Maioria `aConfirmar`; `Daimaru` e `Tokyu Hands` enriquecidos | Parcial | `Fa-So-La, Aeroporto, JP` foi parar em Jundiaí (`BR`) |
| `IMG_3595.PNG` (`print-07`) | `Meiji Shrine` | `1-1 Yoyogikamizonocho, Shibuya, Tokyo 151-8557` | `aConfirmar` (`baixa_confianca`, 2 candidatos) | Travado | Candidato exato (`Meiji Jingu`) estava na lista |
| `IMG_3592.PNG` (`print-08`) | `ABC-MART` | `multi_filial` (sem unidade no print) | `aConfirmar` (`sem_numero_ou_cep`, Myanmar `MM`) | Parcial | Status certo, mas `paisIso: null` levou busca para `MM` |
| `IMG_3591.PNG` (`print-09`) | `HARD OFF Camera Kan (Kichijoji)` | `〒180-0002 Tokyo, Musashino, Kichijoji Higashicho, 1-4-27` | `aConfirmar` (`distancia_acima_limite`, Nagano) | Falhou | Parênteses e nome longo levaram MapKit para Nagano |
| `IMG_3590.PNG` (`print-10`) | `Don Quijote` | `multi_filial` | `aConfirmar` (`baixa_confianca`, 3 em Shinjuku) | Correto | Não travou em filial errada |
| `IMG_3590.PNG` (`print-10`) | `Kappabashi Kitchenware Town` | `3 Chome-18-2 Matsugaya, Taito City, Tokyo 110-0036` | `aConfirmar` (`baixa_confianca`, `Matsugaya 1-Chōme`) | Travado | Região certa, mas regra exigiu confiança de loja única |
| `IMG_3590.PNG` (`print-10`) | `Senso-ji` | `Asakusa 2-3-1, Taito, Tokyo 111-0032` | `aConfirmar` (`baixa_confianca`, 2 no mesmo CEP) | Travado | Ambos os candidatos são do complexo do templo |
| `IMG_3589.PNG` (`print-11`) | `Hakata Furyu` | `2 Chome-8-8 Dogenzaka, Shibuya, Tokyo 150-0043` | `150-0043, Tokyo Shibuya, 8-8, Dogenzaka 2-Chōme` | Acertou | Enriquecido pelo MapKit |
| `IMG_3588.PNG` (`print-12`) | `Menchirashi` | `〒150-0001 Tokyo, Shibuya, Jingumae, 6-13-7 1F` | `150-0001, Tokyo Shibuya, 13-7, Jingumae 6-Chōme` | Acertou | Enriquecido pelo MapKit |
| `IMG_3587.PNG` (`print-13`) | `Cha Cafe Do` | `〒150-0002 Tokyo, Shibuya, 4-4-25 IVY HALL` | `aConfirmar` (`sem_numero_ou_cep`, só `Shibuya`) | Falhou | Limitação do índice do MapKit |
| `IMG_3585.PNG` (`print-14`) | `EDW Yellow` | `〒150-0042 Tokyo, Shibuya, Udagawacho, 26-5 育真 B1F` | `150-0042, 東京都 渋谷区, 宇田川町26-5 育真ビルB1階` | Acertou texto | Pinpoint no mapa caiu no prédio vizinho (`IMG_3801`) |
| `IMG_3584.PNG` (`print-15`) | `Flipper's` | `〒150-0041 Tokyo, Shibuya, Jinnan, 1-15-5 1F` | `150-0041, 東京都 渋谷区, 神南1丁目15-5 神南プラザビル1F` | Acertou | Enriquecido pelo MapKit |
| `IMG_3583.PNG` (`print-16`) | `Loja da Kodak` | `〒150-0001 Tokyo, Shibuya, Jingumae, 4-27-6` | `aConfirmar` (`sem_resultados`) | Falhou | Consulta `"Loja da Kodak Tokyo, Tokyo, JP"` falhou (na 1ª bateria acertou) |
| `IMG_3581.PNG` (`print-17`) | `Mod Tokyo` | `〒101-0036 Tokyo, Chiyoda, Kanda Kitanorimonocho, 15` | `aConfirmar` (`sem_numero_ou_cep`, só `Akihabara`) | Falhou | Limitação do índice do MapKit |
| `IMG_3580.PNG` (`print-18`) | `Kabe Uranai` | `1 Chome-12-24 Shibuya, Tokyo 150-0002` | `aConfirmar` (`sem_numero_ou_cep`, só `Shibuya`) | Falhou | Limitação do índice do MapKit |
| `IMG_3578.PNG` (`print-19`) | `Jyanpara` / `Sofmap` / `Geo Mobile` | `multi_filial` (sem unidade no print) | Todos `aConfirmar` | Correto | Comportamento esperado para multi-filial |
| `IMG_3577.PNG` (`print-20`) | `Odori Takoyaki` | `1-7-24 Dotonbori, Chuo-ku, Osaka, Japan` | `aConfirmar` (`nome_divergente`: `Dotombori 1-Chōme`) | Travado | Endereço literal completo já estava no OCR/IA |

---

## 3. Diagnóstico das 4 Causas Raiz

1. **Descarte/bloqueio de endereço literal já extraído (`Odori Takoyaki`):** quando a IA/OCR já extrai rua + número/CEP, a falha do MapKit em casar o nome do POI não deveria impedir a confirmação do endereço.
2. **Consultas sujas ou em português para o MapKit:** termos em português (`"Loja da Kodak"`, `"Aeroporto"` que desviou `"Fa-So-La"` para Jundiaí) e parênteses (`"(Kichijoji)"`) derrubam o índice do MapKit.
3. **Ausência de `cidade` / `paisIso` na saída da IA:** quando esses campos vêm nulos (`Garlic Bar Nyonnyogo`, `ABC-MART`), o MapKit busca globalmente e retorna resultados na Índia (`IN`) e em Myanmar (`MM`).
4. **Teto do Apple MapKit no Japão:** estabelecimentos menores em Tóquio (`Cha Cafe Do`, `Mod Tokyo`, `Kabe Uranai`, `Garlic Bar Nyonnyogo`) não são encontrados por busca simples no MapKit, embora o Google Maps os encontre mesmo sem endereço no print.

---

## Anexo A — Dados Completos da Base 1 (`corte-vertical/gabarito_enderecos_padrao.json` v2.2)

```json
{
  "versao": "2.2",
  "descricao": "Régua padrão consolidada cruzando os 20 prints únicos do log sta_ocr_ia_2026-12-10T19-46-19.723458.json com os endereços e coordenadas reais de EnderecosCorretosPorImagem.md.",
  "criteriosAvaliacao": {
    "distanciaMaximaMetrosMesmoPredio": 50,
    "exigirPaisCorreto": true,
    "regraMultiFilialSemPista": "Quando o print não indicar a unidade/filial, o esperado é listar candidatos plausíveis em 'a_confirmar' sem travar em uma filial errada."
  },
  "prints": [
    {
      "id": "print-01",
      "ignorarNaAvaliacao": true,
      "arquivoGaleria": null,
      "bytesOriginais": 2249353,
      "ocrMd5": "edbabbc7",
      "pistaOcrOuTexto": "Bolo da Madre Jundiaí 9 de Julho",
      "itensEsperados": [{ "nome": "Bolo da Madre", "cidade": "Jundiaí", "paisIso": "BR", "tipoCaso": "filial_especifica" }]
    },
    {
      "id": "print-02",
      "ignorarNaAvaliacao": true,
      "arquivoGaleria": null,
      "bytesOriginais": 3634678,
      "ocrMd5": "6dc727f0",
      "pistaOcrOuTexto": "O Paulistinha Sanduíches",
      "itensEsperados": [{ "nome": "O Paulistinha Sanduíches", "cidade": "São Paulo", "paisIso": "BR", "tipoCaso": "local_unico" }]
    },
    {
      "id": "print-03",
      "arquivoGaleria": "IMG_3600.PNG",
      "bytesOriginais": 840400,
      "ocrMd5": "a3b486d2",
      "itensEsperados": [
        { "nome": "Maguroya Kurogin", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "2 Chome-11-1 Nipponbashi, Chuo Ward, Osaka, 542-0073, Japan" },
        { "nome": "Kuromonmaru", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Osaka, Japan" },
        { "nome": "Matcha 587", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "2 Chome-6-9 Nipponbashi, Chuo Ward, Osaka, 542-0073, Japan" },
        { "nome": "Grenier Patisserie", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "multi_filial", "enderecoRealEsperado": "Osaka, Japan" },
        { "nome": "Tokito", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒542-0066 Osaka, Chuo Ward, Kawarayamachi, 1 Chome−2−11 からほりかわらやえん101" },
        { "nome": "Kitan Hibiki", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "1 Chome-1-7 Namba, Chuo Ward, Osaka, 542-0076, Japan" }
      ]
    },
    {
      "id": "print-04",
      "arquivoGaleria": "IMG_3599.PNG",
      "bytesOriginais": 3540947,
      "ocrMd5": "2c9f5fe6",
      "itensEsperados": [{ "nome": "Garlic Bar Nyonnyogo", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒150-0047 Tokyo, Shibuya, Kamiyamacho, 7−8 Ｋビル 渋谷1階" }]
    },
    {
      "id": "print-05",
      "arquivoGaleria": "IMG_3598.PNG",
      "bytesOriginais": 2661324,
      "ocrMd5": "fa94b58d",
      "itensEsperados": [{ "nome": "Super Garlic Pasta (Garlic Bar Nyonnyogo)", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒150-0047 Tokyo, Shibuya, Kamiyamacho, 7−8 Ｋビル 渋谷1階" }]
    },
    {
      "id": "print-06",
      "arquivoGaleria": "IMG_3596.PNG",
      "bytesOriginais": 1673447,
      "ocrMd5": "6815db3b",
      "itensEsperados": [{ "nome": "Fujisan Glass (Tajima Glass)", "paisIso": "JP", "tipoCaso": "multi_filial", "enderecoRealEsperado": null }]
    },
    {
      "id": "print-07",
      "arquivoGaleria": "IMG_3595.PNG",
      "bytesOriginais": 3345105,
      "ocrMd5": "da5ea47b",
      "itensEsperados": [{ "nome": "Meiji Shrine", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "1-1 Yoyogikamizonocho, Shibuya, Tokyo 151-8557, Japan" }]
    },
    {
      "id": "print-08",
      "arquivoGaleria": "IMG_3592.PNG",
      "bytesOriginais": 2903422,
      "ocrMd5": "d0edb64b",
      "itensEsperados": [{ "nome": "ABC-MART", "paisIso": "JP", "tipoCaso": "multi_filial", "enderecoRealEsperado": null }]
    },
    {
      "id": "print-09",
      "arquivoGaleria": "IMG_3591.PNG",
      "bytesOriginais": 3597041,
      "ocrMd5": "8ae2f93f",
      "itensEsperados": [{ "nome": "HARD OFF Camera Kan (Kichijoji)", "cidade": "Musashino", "paisIso": "JP", "tipoCaso": "filial_especifica", "enderecoRealEsperado": "Japan, 〒180-0002 Tokyo, Musashino, Kichijoji Higashicho, 1 Chome−4−27 アソルティ吉祥寺本町 エスト 1F", "coordenadasReais": { "latitude": 35.706788, "longitude": 139.580771 } }]
    },
    {
      "id": "print-10",
      "arquivoGaleria": "IMG_3590.PNG",
      "bytesOriginais": 1437762,
      "ocrMd5": "aa3860f8",
      "itensEsperados": [{ "nome": "Kappabashi Kitchenware Town", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "regiao_ou_rua", "enderecoRealEsperado": "3 Chome-18-2 Matsugaya, Taito City, Tokyo 110-0036, Japan" }]
    },
    {
      "id": "print-11",
      "arquivoGaleria": "IMG_3589.PNG",
      "bytesOriginais": 2939658,
      "ocrMd5": "f7d58dbd",
      "itensEsperados": [{ "nome": "Hakata Furyu", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "filial_especifica", "enderecoRealEsperado": "2 Chome-8-8 Dogenzaka, Shibuya, Tokyo 150-0043, Japan", "coordenadasReais": { "latitude": 35.658519, "longitude": 139.698431 } }]
    },
    {
      "id": "print-12",
      "arquivoGaleria": "IMG_3588.PNG",
      "bytesOriginais": 3127256,
      "ocrMd5": "85830c89",
      "itensEsperados": [{ "nome": "Menchirashi", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒150-0001 Tokyo, Shibuya, Jingumae, 6 Chome−13−7 1F", "coordenadasReais": { "latitude": 35.666472, "longitude": 139.705146 } }]
    },
    {
      "id": "print-13",
      "arquivoGaleria": "IMG_3587.PNG",
      "bytesOriginais": 2885728,
      "ocrMd5": "f549a815",
      "itensEsperados": [{ "nome": "Cha Cafe Do", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒150-0002 Tokyo, Shibuya, 4 Chome−4−25 ＩＶＹ ＨＡＬＬ", "coordenadasReais": { "latitude": 35.661398, "longitude": 139.711504 } }]
    },
    {
      "id": "print-14",
      "arquivoGaleria": "IMG_3585.PNG",
      "bytesOriginais": 3692586,
      "ocrMd5": "e0f8c99c",
      "itensEsperados": [{ "nome": "EDW Yellow", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "filial_especifica", "enderecoRealEsperado": "Japan, 〒150-0042 Tokyo, Shibuya, Udagawacho, 26−5 ビル 育真 B1階", "coordenadasReais": { "latitude": 35.6599483, "longitude": 139.6987621 } }]
    },
    {
      "id": "print-15",
      "arquivoGaleria": "IMG_3584.PNG",
      "bytesOriginais": 3009323,
      "ocrMd5": "72fa4328",
      "itensEsperados": [{ "nome": "Flipper's", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "filial_especifica", "enderecoRealEsperado": "Japan, 〒150-0041 Tokyo, Shibuya, Jinnan, 1 Chome−15−5 1F", "coordenadasReais": { "latitude": 35.6635532, "longitude": 139.6995535 } }]
    },
    {
      "id": "print-16",
      "arquivoGaleria": "IMG_3583.PNG",
      "bytesOriginais": 3529608,
      "ocrMd5": "e8d4bd2f",
      "itensEsperados": [{ "nome": "Loja da Kodak (KODAK Harajuku Store)", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒150-0001 Tokyo, Shibuya, Jingumae, 4 Chome−27−6 いちご原宿通りビル", "coordenadasReais": { "latitude": 35.6697212, "longitude": 139.7075627 } }]
    },
    {
      "id": "print-17",
      "arquivoGaleria": "IMG_3581.PNG",
      "bytesOriginais": 3236584,
      "ocrMd5": "5657ebd0",
      "itensEsperados": [{ "nome": "Mod Tokyo", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "Japan, 〒101-0036 Tokyo, Chiyoda City, Kanda Kitanorimonocho, 15番地 Le Nid KANDA 701", "coordenadasReais": { "latitude": 35.692508, "longitude": 139.7734 } }]
    },
    {
      "id": "print-18",
      "arquivoGaleria": "IMG_3580.PNG",
      "bytesOriginais": 2586055,
      "ocrMd5": "badb359a",
      "itensEsperados": [{ "nome": "Kabe Uranai", "cidade": "Tokyo", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "1 Chome-12-24 Shibuya, Tokyo 150-0002, Japan", "coordenadasReais": { "latitude": 35.6601217, "longitude": 139.7031944 } }]
    },
    {
      "id": "print-19",
      "arquivoGaleria": "IMG_3578.PNG",
      "bytesOriginais": 1108498,
      "ocrMd5": "a6158880",
      "itensEsperados": [
        { "nome": "Jyanpara", "paisIso": "JP", "tipoCaso": "multi_filial" },
        { "nome": "Sofmap", "paisIso": "JP", "tipoCaso": "multi_filial" },
        { "nome": "Geo Mobile", "paisIso": "JP", "tipoCaso": "multi_filial" }
      ]
    },
    {
      "id": "print-20",
      "arquivoGaleria": "IMG_3577.PNG",
      "bytesOriginais": 1550606,
      "ocrMd5": "0d3aeb65",
      "itensEsperados": [{ "nome": "Odori Takoyaki (Odoridako Dotonbori)", "cidade": "Osaka", "paisIso": "JP", "tipoCaso": "local_unico", "enderecoRealEsperado": "1-7-24 Dotonbori, Chuo-ku, Osaka, Japan", "coordenadasReais": { "latitude": 34.6686526, "longitude": 135.5029246 } }]
    }
  ]
}
```

---

## Anexo B — Dados Completos da Base 2 (Log `e177e8ae.json` / `sta_ocr_ia_2026-12-10T19-46-19.723458.json`)

### Bateria 1 (`17:39 UTC` — 2026-12-10)
- `17:39:31Z` | `bytes=840400` (`IMG_3600.PNG`) | `Kitan Hibiki` | MapKit: `enriquecido` (`542-0076, Osaka Osaka, 1-7, Namba 1-Chōme, Japan`)
- `17:39:40Z` | `bytes=3540947` (`IMG_3599.PNG`) | `Garlic Bar Nyonnyogo` | MapKit: `sem_resultados` (`Garlic Bar Nyonnyogo, Japan`)
- `17:39:45Z` | `bytes=2661324` (`IMG_3598.PNG`) | `Super Garlic Pasta` | MapKit: `sem_resultados`
- `17:39:56Z–17:40:05Z` | `bytes=1673447` (`IMG_3596.PNG`) | 6 itens (`Tajima Glass`, `Mitsukoshi` -> `JR Osaka Mitsukoshi Isetan`, `Isetan` -> `JR Osaka Mitsukoshi Isetan`, `Takashimaya` -> `baixa_confianca`, `Daimaru` -> `baixa_confianca`, `Loft` -> `baixa_confianca`, `Tokyu Hands` -> `Abeno Q's Mall`, `Narita` -> `sem_numero_ou_cep`, `Haneda` -> `sem_numero_ou_cep`, `Fa-So-La` -> `nome_divergente`, `Kappabashi` -> `Higo-bashi Bridge`)
- `17:40:09Z` | `bytes=3345105` (`IMG_3595.PNG`) | `Meiji Shrine` | `iaStatus: erro` (HTTP 503) -> AutoRetry `17:40:21Z`: `baixa_confianca` (`Meiji Jingu Gaien` vs `Meiji Jingu`)
- `17:40:25Z` / `17:40:30Z` | `bytes=2903422` (`IMG_3592.PNG`) | `ABC-MART` | `sem_numero_ou_cep` (`China, Jiangxi, Xinyu`)
- `17:40:37Z` | `bytes=3597041` (`IMG_3591.PNG`) | `HARD OFF Camera Kan (Kichijoji)` | `sem_resultados` (`expectedCountryIso: US`)
- `17:40:46Z–17:40:48Z` | `bytes=1437762` (`IMG_3590.PNG`) | `Don Quijote` (`baixa_confianca`), `Kappabashi Kitchenware Town` (`Seria` em Ginza), `Senso-ji` (`enriquecido` errado: `Senso-ji Temple Bentendo` em Shibuya)
- `17:40:58Z` | `bytes=2939658` (`IMG_3589.PNG`) | `Hakata Furyu` | `baixa_confianca` (3 candidatos)
- `17:41:02Z–17:41:03Z` | `bytes=3127256` (`IMG_3588.PNG`) | `Menchirashi` (`sem_numero_ou_cep`), `NUBIAN` (`baixa_confianca`)
- `17:41:09Z` / `17:41:13Z` | `bytes=2885728` (`IMG_3587.PNG`) | `Cha Cafe Do` | `pais_divergente` (`Chattanooga, US`)
- `17:41:18Z` | `bytes=3428539` (`IMG_3586.PNG`) | `Shibuya` | `baixa_confianca`
- `17:41:24Z` | `bytes=3692586` (`IMG_3585.PNG`) | `EDW Yellow` | `enriquecido` (`150-0042, 東京都 渋谷区, 宇田川町26-5 育真ビルB1階`)
- `17:41:34Z` / `17:41:44Z` | `bytes=3009323` (`IMG_3584.PNG`) | `Flipper's` | `baixa_confianca` (3 candidatos)
- `17:41:48Z` | `bytes=3529608` (`IMG_3583.PNG`) | `Loja da Kodak` | `enriquecido` (`KODAK Harajuku Store — 150-0001, Tokyo Shibuya, 27-6, Jingumae 4-Chōme`)
- `17:41:55Z` | `bytes=3236584` (`IMG_3581.PNG`) | `Mod Tokyo` | `sem_numero_ou_cep` (`Tóquio, Japão`)
- `17:42:05Z` | `bytes=2586055` (`IMG_3580.PNG`) | `Kabe Uranai` | `sem_numero_ou_cep` (`Tóquio, Japão`)
- `17:42:13Z` -> AutoRetry `17:42:19Z–17:42:22Z` | `bytes=1108498` (`IMG_3578.PNG`) | `Jyanpara` (`sem_numero_ou_cep`), `Sofmap` (`baixa_confianca`), `Geo Mobile` (`sem_numero_ou_cep`)
- `17:42:27Z` | `bytes=1550606` (`IMG_3577.PNG`) | `Odoridako Dotonbori` | `nome_divergente` (`Dotombori 1-Chōme`)

### Bateria 2 (`19:19 UTC` — 2026-12-10)
- `19:19:05Z` / `19:19:15Z` (HTTP 503) -> `19:19:23Z` | `bytes=2249353` (BR) | `Bolo da Madre Jundiaí 9 de Julho` | `enriquecido` (`Av. Nove de Julho, 1900, Jundiaí`)
- `19:19:37Z` | `bytes=3634678` (BR) | `O Paulistinha Sanduíches` | `enriquecido` (`Maxi Shopping Jundiaí`)
- `19:19:51Z–19:19:54Z` | `bytes=840400` (`IMG_3600.PNG`) | `Maguroya Kurogin` (`enriquecido`), `Kuromonmaru` (`aConfirmar`), `Matcha 587` (`enriquecido`), `Grenier Patisserie` (`enriquecido`), `Tokito` (`enriquecido`), `Kitan Hibiki` (`enriquecido`)
- `19:19:58Z` | `bytes=3540947` (`IMG_3599.PNG`) | `Garlic Bar Nyonnyogo` | `pais_divergente` (`Patna, India`)
- `19:20:01Z` | `bytes=2661324` (`IMG_3598.PNG`) | `Super Garlic Pasta` | `sem_resultados`
- `19:20:09Z–19:20:19Z` | `bytes=1673447` (`IMG_3596.PNG`) | `Tajima Glass` (`baixa_confianca`), `Mitsukoshi` (`sem_numero_ou_cep`), `Isetan` (`baixa_confianca`), `Takashimaya` (`baixa_confianca`), `Daimaru` (`enriquecido`), `Loft` (`baixa_confianca`), `Tokyu Hands` (`enriquecido`), `Aeroporto de Narita` (`sem_numero_ou_cep`), `Aeroporto de Haneda` (`baixa_confianca`), `Fa-So-La` (`pais_divergente` -> `Jundiaí, BR`), `Kappabashi` (`baixa_confianca`)
- `19:20:24Z` | `bytes=3345105` (`IMG_3595.PNG`) | `Meiji Shrine` | `baixa_confianca` (`Meiji Jingu Gaien` vs `Meiji Jingu`)
- `19:20:28Z` | `bytes=2903422` (`IMG_3592.PNG`) | `ABC-MART` | `sem_numero_ou_cep` (`Myanmar`)
- `19:20:35Z` | `bytes=3597041` (`IMG_3591.PNG`) | `HARD OFF Camera Kan (Kichijoji)` | `distancia_acima_limite` (Nagano)
- `19:20:40Z–19:20:41Z` | `bytes=1437762` (`IMG_3590.PNG`) | `Don Quijote` (`baixa_confianca`), `Kappabashi Kitchenware Town` (`baixa_confianca`), `Senso-ji` (`baixa_confianca`)
- `19:20:45Z` | `bytes=2939658` (`IMG_3589.PNG`) | `Hakata Furyu` | `enriquecido` (`150-0043, Tokyo Shibuya, 8-8, Dogenzaka 2-Chōme`)
- `19:20:49Z` | `bytes=3127256` (`IMG_3588.PNG`) | `Menchirashi` | `enriquecido` (`150-0001, Tokyo Shibuya, 13-7, Jingumae 6-Chōme`)
- `19:20:52Z` | `bytes=2885728` (`IMG_3587.PNG`) | `Cha Cafe Do` | `sem_numero_ou_cep` (`Shibuya`)
- `19:21:01Z` | `bytes=3692586` (`IMG_3585.PNG`) | `EDW Yellow` | `enriquecido` (`150-0042, 東京都 渋谷区, 宇田川町26-5 育真ビルB1階`)
- `19:21:05Z` | `bytes=3009323` (`IMG_3584.PNG`) | `Flipper's` | `enriquecido` (`150-0041, 東京都 渋谷区, 神南1丁目15-5 神南プラザビル1F`)
- `19:21:15Z` | `bytes=3529608` (`IMG_3583.PNG`) | `Loja da Kodak` | `sem_resultados`
- `19:21:26Z` | `bytes=3236584` (`IMG_3581.PNG`) | `Mod Tokyo` | `sem_numero_ou_cep` (`Akihabara`)
- `19:21:29Z` | `bytes=2586055` (`IMG_3580.PNG`) | `Kabe Uranai` | `sem_numero_ou_cep` (`Shibuya`)
- `19:21:48Z–19:21:50Z` | `bytes=1108498` (`IMG_3578.PNG`) | `Jyanpara` (`sem_numero_ou_cep`), `Sofmap` (`baixa_confianca`), `Geo Mobile` (`sem_numero_ou_cep`)
- `19:21:54Z` | `bytes=1550606` (`IMG_3577.PNG`) | `Odori Takoyaki` | `nome_divergente` (`Dotombori 1-Chōme`)
