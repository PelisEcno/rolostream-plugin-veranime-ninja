import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:rolostream_core/rolostream_core.dart';

/// Scraper de Anime Ninja (https://www.veranime.ninja), un WordPress con el tema DooPlay.
///
/// - Series en `/anime/{slug}/`, películas en `/pelicula/{slug}/`.
/// - Episodios en `/ver/{slug}[-sN]-episodio-{n}/`. El número de la URL no siempre es el real
///   (hay `s2-episodio-34` para el 2×10): el bueno es el de `.numerando` ("2 - 10").
/// - Cada episodio tiene una opción de reproductor DooPlay; `admin-ajax` devuelve el iframe, que
///   suele ser un "multiserver" de darkanimes.com con las URLs cifradas (base64 + XOR con `pk`).
class VeranimeNinjaPlugin {
  VeranimeNinjaPlugin([Dio? dio])
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              responseType: ResponseType.plain,
              headers: const {'User-Agent': userAgent, 'Accept-Language': 'es-ES,es;q=0.9'},
            ));

  static const baseUrl = 'https://www.veranime.ninja';
  static const userAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36';

  /// Las series con temporadas codifican `numero = temporada * 10000 + episodio` (igual que
  /// Cuevana; la app lo muestra como "T2 E4"). La temporada 1 usa el número a secas.
  static const seasonFactor = 10000;

  final Dio _dio;

  Future<Document> _page(String url) async {
    final res = await _dio.get<String>(url);
    return html.parse(res.data ?? '');
  }

  // ───────────────────────────── helpers ─────────────────────────────

  static String _abs(String url) => url.startsWith('http') ? url : '$baseUrl$url';

  /// TMDB sirve la miniatura en w92/w185: se pide una más grande.
  static String _img(Element? img) {
    final src = img?.attributes['data-src'] ?? img?.attributes['src'] ?? '';
    return src.replaceFirst(RegExp(r'/t/p/w\d+/'), '/t/p/w342/');
  }

  static String _year(String text) => RegExp(r'(19|20)\d{2}').firstMatch(text)?.group(0) ?? '';

  /// `anime/{slug}` → `{slug}`; `pelicula/{slug}` → `pelicula/{slug}` (para distinguirlas).
  static String slugFromUrl(String url) {
    final segs = Uri.tryParse(url)?.pathSegments.where((s) => s.isNotEmpty).toList() ?? const [];
    if (segs.isEmpty) return url;
    if (segs.length >= 2 && segs[0] == 'pelicula') return 'pelicula/${segs[1]}';
    if (segs.length >= 2 && segs[0] == 'anime') return segs[1];
    return segs.last;
  }

  static final _episodeRe = RegExp(r'/ver/(.+?)(?:-s(\d+))?-episodio-(\d+)/?$');

  static ({String slug, int numero})? parseEpisodeUrl(String url) {
    final m = _episodeRe.firstMatch(Uri.tryParse(url)?.path ?? url);
    if (m == null) return null;
    final season = int.tryParse(m.group(2) ?? '') ?? 1;
    return (slug: m.group(1)!, numero: _encode(season, int.parse(m.group(3)!)));
  }

  static int _encode(int season, int episode) => season <= 1 ? episode : season * seasonFactor + episode;

  /// Tarjetas `article.item` de los listados (catálogo, géneros, años, portada).
  static List<FilterAnime> _cards(Iterable<Element> articles) {
    final out = <FilterAnime>[];
    final seen = <String>{};
    for (final a in articles) {
      final link = a.querySelector('.data h3 a') ?? a.querySelector('a[href]');
      final url = link?.attributes['href'] ?? '';
      if (url.isEmpty || !seen.add(url)) continue;
      final img = a.querySelector('.poster img');
      out.add(FilterAnime(
        titulo: (link!.text.trim().isNotEmpty ? link.text : img?.attributes['alt'] ?? '').trim(),
        url: _abs(url),
        imagen: _img(img),
        tipo: a.classes.contains('movies') || url.contains('/pelicula/') ? 'Película' : 'Anime',
        anio: _year(a.querySelector('.data span')?.text ?? ''),
      ));
    }
    return out;
  }

  // ───────────────────────────── búsqueda ─────────────────────────────

  Future<List<AnimeResult>> search(String query) async {
    final doc = await _page(Uri.parse('$baseUrl/').replace(queryParameters: {'s': query}).toString());
    final out = <AnimeResult>[];
    for (final item in doc.querySelectorAll('.result-item article')) {
      final link = item.querySelector('.details .title a');
      final url = link?.attributes['href'] ?? '';
      if (url.isEmpty) continue;
      out.add(AnimeResult(nombre: link!.text.trim(), url: url, imagen: _img(item.querySelector('.image img'))));
    }
    return out;
  }

  // ───────────────────────────── detalle ─────────────────────────────

  Future<AnimeDetail> getAnime(String slug) async {
    final isMovie = slug.startsWith('pelicula/');
    final url = isMovie ? '$baseUrl/$slug/' : '$baseUrl/anime/$slug/';
    final doc = await _page(url);
    final titulo = doc.querySelector('.sheader .data h1')?.text.trim() ?? doc.querySelector('h1')?.text.trim() ?? slug;
    final sinopsis = doc.querySelectorAll('#info .wp-content p, .wp-content p').map((p) => p.text.trim()).firstWhere(
          (t) => t.isNotEmpty,
          orElse: () => '',
        );
    final imagen = _img(doc.querySelector('.sheader .poster img'));
    final generos = {
      for (final a in doc.querySelectorAll('.sgeneros a'))
        if (a.text.trim().isNotEmpty) a.text.trim(),
    }.toList();

    final episodios = <Episode>[];
    if (isMovie) {
      episodios.add(Episode(numero: 1, url: url, titulo: titulo));
    } else {
      for (final li in doc.querySelectorAll('#seasons ul.episodios li')) {
        final a = li.querySelector('.episodiotitle a');
        final href = a?.attributes['href'] ?? '';
        final n = RegExp(r'(\d+)\s*-\s*(\d+)').firstMatch(li.querySelector('.numerando')?.text ?? '');
        if (href.isEmpty || n == null) continue;
        final season = int.parse(n.group(1)!);
        final ep = int.parse(n.group(2)!);
        // Temporada 0 = especiales: con la codificación chocarían con la temporada 1.
        if (season == 0) continue;
        episodios.add(Episode(numero: _encode(season, ep), url: href, titulo: a!.text.trim()));
      }
      episodios.sort((x, y) => x.numero.compareTo(y.numero));
    }
    return AnimeDetail(
      titulo: titulo,
      sinopsis: sinopsis,
      imagen: imagen,
      // DooPlay no publica el estado; se marca en emisión si está en el horario.
      estado: '',
      generos: generos,
      episodios: episodios,
    );
  }

  // ───────────────────────────── servidores ─────────────────────────────

  /// URL de la página del episodio: la del listado (la de verdad) o, si no aparece, la que sigue
  /// el patrón del sitio.
  Future<String> _episodePageUrl(String slug, int numero) async {
    if (slug.startsWith('pelicula/')) return '$baseUrl/$slug/';
    try {
      final d = await getAnime(slug);
      for (final e in d.episodios) {
        if (e.numero == numero) return e.url;
      }
    } catch (_) {
      // Slug sacado de una URL de episodio que no coincide con el de la serie: se arma la URL.
    }
    final season = numero >= seasonFactor ? numero ~/ seasonFactor : 1;
    final ep = numero >= seasonFactor ? numero % seasonFactor : numero;
    return '$baseUrl/ver/$slug${season > 1 ? '-s$season' : ''}-episodio-$ep/';
  }

  Future<List<VideoServer>> getServers(String slug, int numero) async {
    final pageUrl = await _episodePageUrl(slug, numero);
    final doc = await _page(pageUrl);
    final servers = <VideoServer>[];
    final seen = <String>{};
    for (final opt in doc.querySelectorAll('.dooplay_player_option')) {
      final post = opt.attributes['data-post'];
      final nume = opt.attributes['data-nume'];
      final type = opt.attributes['data-type'];
      if (post == null || nume == null || type == null || nume == 'trailer') continue;
      final embed = await _embedUrl(post, nume, type, pageUrl);
      if (embed == null || embed.isEmpty) continue;
      if (Uri.tryParse(embed)?.host.contains('darkanimes') ?? false) {
        for (final s in await _multiserver(embed)) {
          if (seen.add(s.url)) servers.add(s);
        }
      } else if (seen.add(embed)) {
        final label = opt.querySelector('.title')?.text.trim() ?? '';
        servers.add(VideoServer(nombre: serverName(embed, fallback: label), url: embed));
      }
    }
    return servers;
  }

  Future<String?> _embedUrl(String post, String nume, String type, String referer) async {
    final res = await _dio.post<String>(
      '$baseUrl/wp-admin/admin-ajax.php',
      data: {'action': 'doo_player_ajax', 'post': post, 'nume': nume, 'type': type},
      options: Options(contentType: Headers.formUrlEncodedContentType, headers: {'Referer': referer}),
    );
    final data = jsonDecode(res.data ?? '{}');
    if (data is! Map) return null;
    final url = '${data['embed_url'] ?? ''}'.trim();
    // A veces viene como `<iframe src="…">`.
    return RegExp(r'''src=["']([^"']+)''').firstMatch(url)?.group(1) ?? url;
  }

  /// Página "multiserver" de darkanimes.com: pestañas por idioma y botones con `data-url`
  /// cifrada (base64 + XOR con la clave `pk` del config de la página).
  Future<List<VideoServer>> _multiserver(String url) async {
    final res = await _dio.get<String>(url, options: Options(headers: {'Referer': '$baseUrl/'}));
    final body = res.data ?? '';
    final key = RegExp(r'"pk"\s*:\s*"([^"]+)"').firstMatch(body)?.group(1);
    if (key == null) return const [];
    final doc = html.parse(body);
    final langs = {
      for (final b in doc.querySelectorAll('button.msp-lang'))
        b.attributes['data-lang'] ?? '': b.attributes['title'] ?? '',
    };
    final out = <VideoServer>[];
    for (final list in doc.querySelectorAll('ul.msp-list')) {
      final lang = _shortLang(langs[list.attributes['data-lang']] ?? '');
      for (final b in list.querySelectorAll('button.msp-server')) {
        final enc = b.attributes['data-url'];
        if (enc == null) continue;
        final raw = decodeServerUrl(enc, key);
        if (raw == null) continue;
        final link = cleanEmbedUrl(raw);
        final name = serverName(link, fallback: b.querySelector('.msp-server-name')?.text.trim() ?? '');
        out.add(VideoServer(nombre: lang.isEmpty ? name : '$name ($lang)', url: link));
      }
    }
    return out;
  }

  /// Filemoon (y sus espejos) agrega el nombre del archivo tras el código: `/e/{code}/{nombre}`.
  /// El extractor del proxy toma el último segmento como código, así que se quita.
  static String cleanEmbedUrl(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    if (!host.contains('filemoo') && !host.contains('byse')) return url;
    return url.replaceFirstMapped(RegExp(r'(/e/[A-Za-z0-9]+)/.+$'), (m) => m.group(1)!);
  }

  /// base64 → XOR con [key] (la clave se repite).
  static String? decodeServerUrl(String encoded, String key) {
    try {
      final bytes = base64.decode(encoded);
      final k = utf8.encode(key);
      final out = [for (var i = 0; i < bytes.length; i++) bytes[i] ^ k[i % k.length]];
      final url = utf8.decode(out);
      return url.startsWith('http') ? url : null;
    } catch (_) {
      return null;
    }
  }

  static String _shortLang(String lang) {
    final l = lang.toLowerCase();
    if (l.contains('latino')) return 'Latino';
    if (l.contains('castellano') || l.contains('español')) return 'Castellano';
    if (l.contains('sub') || l.contains('japon')) return 'Sub';
    return lang;
  }

  /// Fragmento del dominio → nombre que el reproductor de RoloStream reconoce como extractor del
  /// proxy. Los espejos de Voe, Byse y Lulu usan dominios aleatorios.
  static const _domainNames = {
    'voe.sx': 'Voe', 'allisonargueworker': 'Voe', 'loritrainingstate': 'Voe',
    'byse': 'Byse', 'filemoon': 'Filemoon', 'filemooon': 'Filemoon',
    'lulu': 'Lulustream', 'luplaylu': 'Lulustream', 'lplaygo': 'Lulustream',
    'mp4upload': 'Mp4upload', 'savefiles': 'SaveFiles', 'hexload': 'Hexload',
    'playmogo': 'Doodstream', 'dood': 'Doodstream', 'dsvplay': 'Doodstream',
    'mixdrop': 'Mixdrop', 'mixdroop': 'Mixdrop', 'mxdrop': 'Mixdrop', 'streamtape': 'Streamtape',
    'streamwish': 'Streamwish', 'swish': 'Streamwish', 'vibuxer': 'Streamwish',
    // EarnVids/morencius redirigen a vidhigh-play.com: extractor `vidhigh` del proxy.
    'vidhide': 'VidHide', 'morencius': 'VidHigh', 'earnvids': 'VidHigh', 'vidhigh': 'VidHigh',
    'zilla-networks': 'Zilla', 'uns.bio': 'UPNShare', 'upns': 'UPNShare',
    'yourupload': 'YourUpload', 'ok.ru': 'Okru', 'uqload': 'Uqload',
    'mega.nz': 'Mega', 'mediafire': 'Mediafire',
  };

  static String serverName(String url, {String fallback = ''}) {
    final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
    for (final e in _domainNames.entries) {
      if (host.contains(e.key)) return e.value;
    }
    if (fallback.isNotEmpty) return fallback;
    return host.replaceFirst(RegExp(r'^www\.'), '').split('.').first;
  }

  // ───────────────────────────── portada ─────────────────────────────

  /// Items de la portada entre el `<h2>` [title] y el siguiente `<h2>`.
  static List<Element> _homeSection(Document doc, String title) {
    final out = <Element>[];
    var inside = false;
    for (final e in doc.querySelectorAll('h2, article.item')) {
      if (e.localName == 'h2') {
        if (inside) break;
        inside = e.text.toUpperCase().contains(title);
      } else if (inside) {
        out.add(e);
      }
    }
    return out;
  }

  Future<List<RecentEpisode>> getLatestEpisodes() async {
    final doc = await _page('$baseUrl/');
    final out = <RecentEpisode>[];
    for (final a in _homeSection(doc, 'EPISODIOS RECIENTES')) {
      final url = a.querySelector('.poster a')?.attributes['href'] ?? '';
      if (!url.contains('/ver/')) continue;
      final img = a.querySelector('.poster img');
      out.add(RecentEpisode(
        titulo: img?.attributes['alt']?.trim() ?? a.querySelector('.data h3')?.text.trim() ?? '',
        url: url,
        imagen: _img(img),
        fecha: a.querySelector('.time')?.text.trim() ?? '',
      ));
    }
    return out;
  }

  Future<List<RecentSerie>> getRecentSeries() async {
    final doc = await _page('$baseUrl/');
    return [
      for (final c in _cards(_homeSection(doc, 'ANIMES RECIENTES')))
        RecentSerie(titulo: c.titulo, url: c.url, imagen: c.imagen),
    ];
  }

  // ───────────────────────────── en emisión ─────────────────────────────

  /// El horario semanal (`/horario-animeninja/`) es la lista de lo que está en emisión. No tiene
  /// páginas.
  Future<List<AiringAnime>> getAiringAnimes({int page = 1}) async {
    if (page > 1) return const [];
    final doc = await _page('$baseUrl/horario-animeninja/');
    final out = <AiringAnime>[];
    final seen = <String>{};
    for (final card in doc.querySelectorAll('.dpt-card')) {
      final url = card.querySelector('a.dpt-card-link')?.attributes['href'] ?? '';
      if (url.isEmpty || !seen.add(url)) continue;
      out.add(AiringAnime(
        titulo: card.querySelector('.dpt-card-title')?.text.trim() ?? '',
        url: url,
        imagen: _img(card.querySelector('img')),
        tipo: (card.querySelector('.dpt-lang')?.text.trim() ?? '').replaceFirst('Audio ', ''),
        anio: '',
      ));
    }
    return out;
  }

  // ───────────────────────────── filtros ─────────────────────────────

  String? _glossaryNonce;

  /// El glosario (filtro por letra) exige el nonce de `dtGonza` de la portada.
  Future<String> _nonce() async {
    if (_glossaryNonce != null) return _glossaryNonce!;
    final res = await _dio.get<String>('$baseUrl/');
    final m = RegExp(r'dtGonza\s*=\s*\{[^}]*"nonce":"([a-f0-9]+)"').firstMatch(res.data ?? '');
    return _glossaryNonce = m?.group(1) ?? '';
  }

  /// El sitio no combina filtros: se usa el primero que venga, en este orden: letra, género,
  /// año, categoría.
  Future<List<FilterAnime>> getAnimesByFilter({
    String genero = 'false',
    String fecha = 'false',
    String letra = 'false',
    String categoria = 'false',
    int page = 1,
  }) async {
    final movies = categoria == 'pelicula';
    if (letra != 'false') {
      if (page > 1) return const [];
      final res = await _dio.get<String>('$baseUrl/wp-json/dooplay/glossary/', queryParameters: {
        'term': letra.toLowerCase(),
        'nonce': await _nonce(),
        'type': movies ? 'movies' : 'tvshows',
      });
      final data = jsonDecode(res.data ?? '{}');
      if (data is! Map) return const [];
      return [
        for (final v in data.values)
          if (v is Map)
            FilterAnime(
              titulo: '${v['title'] ?? ''}',
              url: '${v['url'] ?? ''}',
              imagen: '${v['img'] ?? ''}'.replaceFirst(RegExp(r'/t/p/w\d+/'), '/t/p/w342/'),
              tipo: movies ? 'Película' : 'Anime',
              anio: '${v['year'] ?? ''}',
            ),
      ];
    }
    final String path;
    if (genero != 'false') {
      path = 'genero/$genero';
    } else if (fecha != 'false') {
      path = 'release/$fecha';
    } else {
      path = movies ? 'pelicula' : 'anime';
    }
    final url = page > 1 ? '$baseUrl/$path/page/$page/' : '$baseUrl/$path/';
    try {
      final doc = await _page(url);
      return _cards(doc.querySelectorAll('.items article.item, article.item'));
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const []; // pasado de la última página
      rethrow;
    }
  }
}
