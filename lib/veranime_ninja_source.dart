import 'package:rolostream_core/rolostream_core.dart';

import 'veranime_ninja_plugin.dart';

/// Fuente Anime Ninja (veranime.ninja) para RoloStream.
class VeranimeNinjaSource extends SourcePlugin {
  VeranimeNinjaSource([VeranimeNinjaPlugin? plugin]) : _plugin = plugin ?? VeranimeNinjaPlugin();

  final VeranimeNinjaPlugin _plugin;

  @override
  String get id => 'veranime_ninja';
  @override
  String get name => 'Anime Ninja';

  @override
  FilterOptions get filterOptions => FilterOptions(
        generos: const [
          FilterOption('false', 'Todos'),
          FilterOption('audio-latino', 'Audio Latino'),
          FilterOption('audio-castellano', 'Audio Castellano'),
          FilterOption('accion', 'Acción'),
          FilterOption('antropomorfico', 'Antropomórfico'),
          FilterOption('artes-marciales', 'Artes Marciales'),
          FilterOption('aventura', 'Aventura'),
          FilterOption('bl', 'BL'),
          FilterOption('carreras', 'Carreras'),
          FilterOption('ciencia-ficcion', 'Ciencia Ficción'),
          FilterOption('comedia', 'Comedia'),
          FilterOption('cosas-de-la-vida', 'Cosas de la vida'),
          FilterOption('deportes', 'Deportes'),
          FilterOption('detectives', 'Detectives'),
          FilterOption('drama', 'Drama'),
          FilterOption('ecchi', 'Ecchi'),
          FilterOption('escolares', 'Escolares'),
          FilterOption('espacial', 'Espacial'),
          FilterOption('familia', 'Familia'),
          FilterOption('fantasia', 'Fantasía'),
          FilterOption('gl', 'GL'),
          FilterOption('gore', 'Gore'),
          FilterOption('gourmet', 'Gourmet'),
          FilterOption('guerra-y-politica', 'Guerra y política'),
          FilterOption('harem', 'Harem'),
          FilterOption('historico', 'Histórico'),
          FilterOption('idol', 'Idol'),
          FilterOption('infantil', 'Infantil'),
          FilterOption('isekai', 'Isekai'),
          FilterOption('josei', 'Josei'),
          FilterOption('juegos-estrategia', 'Juegos Estrategia'),
          FilterOption('mahou-shoujo', 'Mahou Shoujo'),
          FilterOption('mecha', 'Mecha'),
          FilterOption('militar', 'Militar'),
          FilterOption('misterio', 'Misterio'),
          FilterOption('mitologia', 'Mitología'),
          FilterOption('musica', 'Música'),
          FilterOption('parodia', 'Parodia'),
          FilterOption('psicologico', 'Psicológico'),
          FilterOption('recuentos-de-la-vida', 'Recuentos de la Vida'),
          FilterOption('romance', 'Romance'),
          FilterOption('samurai', 'Samurai'),
          FilterOption('sci-fi', 'Sci-Fi'),
          FilterOption('seinen', 'Seinen'),
          FilterOption('shoujo', 'Shoujo'),
          FilterOption('shoujo-ai', 'Shoujo Ai'),
          FilterOption('shounen', 'Shounen'),
          FilterOption('shounen-ai', 'Shounen Ai'),
          FilterOption('slice-of-life', 'Slice of Life'),
          FilterOption('sobrenatural', 'Sobrenatural'),
          FilterOption('superpoderes', 'Superpoderes'),
          FilterOption('suspenso', 'Suspenso'),
          FilterOption('terror', 'Terror'),
          FilterOption('thriller', 'Thriller'),
          FilterOption('vampiros', 'Vampiros'),
          FilterOption('western', 'Western'),
        ],
        anios: [
          const FilterOption('false', 'Todos'),
          for (var y = DateTime.now().year; y >= 1971; y--) FilterOption('$y', '$y'),
        ],
        letras: [
          const FilterOption('false', 'Todas'),
          for (final c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) FilterOption(c.toLowerCase(), c),
        ],
        categorias: const [
          FilterOption('false', 'Animes'),
          FilterOption('pelicula', 'Películas'),
        ],
      );

  @override
  String slugFromUrl(String url) => VeranimeNinjaPlugin.slugFromUrl(url);

  @override
  ({String slug, int numero})? parseEpisodeUrl(String url) => VeranimeNinjaPlugin.parseEpisodeUrl(url);

  @override
  Future<List<AnimeResult>> search(String query) => _plugin.search(query);

  @override
  Future<AnimeDetail> getAnime(String slug) => _plugin.getAnime(slug);

  @override
  Future<List<VideoServer>> getServers(String slug, int numero) => _plugin.getServers(slug, numero);

  @override
  Future<List<RecentEpisode>> getLatestEpisodes() => _plugin.getLatestEpisodes();

  @override
  Future<List<RecentSerie>> getRecentSeries() => _plugin.getRecentSeries();

  @override
  Future<List<AiringAnime>> getAiringAnimes({int page = 1}) => _plugin.getAiringAnimes(page: page);

  @override
  Future<List<FilterAnime>> getAnimesByFilter({
    String genero = 'false',
    String fecha = 'false',
    String letra = 'false',
    String categoria = 'false',
    int page = 1,
  }) =>
      _plugin.getAnimesByFilter(genero: genero, fecha: fecha, letra: letra, categoria: categoria, page: page);
}
