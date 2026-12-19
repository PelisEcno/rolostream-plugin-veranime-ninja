# veranime_ninja_plugin

Fuente Anime Ninja (https://www.veranime.ninja) para RoloStream.

- Búsqueda, detalle (series con temporadas y películas), servidores, episodios y series recientes,
  en emisión (horario) y filtros (género, año, letra, animes/películas).
- Temporadas: `numero = temporada * 10000 + episodio` (la temporada 1 va sin codificar).
- Servidores: opción DooPlay → `admin-ajax` → multiserver de darkanimes.com (URLs en base64 + XOR).

Prueba contra el sitio real:

```bash
dart run test_veranime_ninja.dart
```
