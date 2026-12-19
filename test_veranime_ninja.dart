// Prueba contra el sitio real: dart run test_veranime_ninja.dart
import 'dart:io';

import 'package:veranime_ninja_plugin/veranime_ninja_source.dart';

var _fails = 0;

void check(String what, bool ok, [String detail = '']) {
  if (!ok) _fails++;
  stdout.writeln('${ok ? '✓' : '✗'} $what${detail.isEmpty ? '' : '  $detail'}');
}

Future<void> step(String what, Future<void> Function() body) async {
  try {
    await body();
  } catch (e) {
    check(what, false, '$e');
  }
}

Future<void> main() async {
  final src = VeranimeNinjaSource();

  await step('búsqueda', () async {
    final r = await src.search('naruto');
    check('búsqueda "naruto"', r.isNotEmpty, '${r.length} resultados, 1º: ${r.isEmpty ? '-' : r.first.nombre}');
  });

  await step('detalle con temporadas', () async {
    final d = await src.getAnime('kusuriya-no-hitorigoto');
    final t2 = d.episodios.where((e) => e.numero ~/ 10000 == 2).length;
    check('detalle Kusuriya', d.titulo.isNotEmpty && d.episodios.length > 24,
        '${d.titulo}: ${d.episodios.length} eps, T2=$t2, géneros=${d.generos.join(', ')}');
    check('sinopsis e imagen', d.sinopsis.isNotEmpty && d.imagen.startsWith('http'));
    // 2×10 vive en `s2-episodio-34`: el número sale de `.numerando`, no de la URL.
    final e = d.episodios.where((e) => e.numero == 20010).toList();
    check('T2 E10 usa la URL real', e.isNotEmpty && e.first.url.contains('s2-episodio-34'), e.isEmpty ? '' : e.first.url);
  });

  await step('película', () async {
    final slug = src.slugFromUrl('https://www.veranime.ninja/pelicula/akira/');
    final d = await src.getAnime(slug);
    check('película Akira', slug == 'pelicula/akira' && d.episodios.length == 1, d.titulo);
    final s = await src.getServers(slug, 1);
    check('servidores película', s.isNotEmpty, s.map((e) => e.nombre).take(6).join(', '));
  });

  await step('recientes y servidores', () async {
    final eps = await src.getLatestEpisodes();
    check('episodios recientes', eps.isNotEmpty, '${eps.length}, 1º: ${eps.isEmpty ? '-' : eps.first.titulo} (${eps.isEmpty ? '' : eps.first.fecha})');
    final parsed = eps.isEmpty ? null : src.parseEpisodeUrl(eps.first.url);
    check('parseEpisodeUrl', parsed != null, '$parsed');
    if (parsed == null) return;
    final servers = await src.getServers(parsed.slug, parsed.numero);
    check('servidores del reciente', servers.isNotEmpty, '${servers.length}');
    for (final s in servers) {
      stdout.writeln('    ${s.nombre.padRight(24)} ${s.url}');
    }
  });

  await step('servidores T2 E10 (URL con número distinto)', () async {
    final s = await src.getServers('kusuriya-no-hitorigoto', 20010);
    check('servidores 2×10', s.isNotEmpty, '${s.length}');
  });

  await step('series recientes', () async {
    final r = await src.getRecentSeries();
    check('series recientes', r.isNotEmpty, '${r.length}, 1º: ${r.isEmpty ? '-' : r.first.titulo}');
  });

  await step('en emisión', () async {
    final r = await src.getAiringAnimes();
    check('en emisión (horario)', r.isNotEmpty, '${r.length}, 1º: ${r.isEmpty ? '-' : '${r.first.titulo} [${r.first.tipo}]'}');
  });

  await step('filtros', () async {
    final g = await src.getAnimesByFilter(genero: 'accion', page: 2);
    check('género acción p.2', g.isNotEmpty, '${g.length}, 1º: ${g.isEmpty ? '-' : g.first.titulo}');
    final y = await src.getAnimesByFilter(fecha: '2024');
    check('año 2024', y.isNotEmpty, '${y.length}');
    final l = await src.getAnimesByFilter(letra: 'b');
    check('letra B', l.isNotEmpty && l.every((e) => e.titulo.toLowerCase().startsWith('b')), '${l.length}');
    final m = await src.getAnimesByFilter(categoria: 'pelicula');
    check('películas', m.isNotEmpty && m.first.tipo == 'Película', '${m.length}');
    final all = await src.getAnimesByFilter();
    check('catálogo', all.length >= 20, '${all.length}');
    final end = await src.getAnimesByFilter(fecha: '2024', page: 999);
    check('página inexistente → vacío', end.isEmpty);
  });

  stdout.writeln(_fails == 0 ? '\nTodo OK' : '\n$_fails fallos');
  exit(_fails == 0 ? 0 : 1);
}
