/// Kode Metal bersama untuk semua benda berair di app: pipa di antara tangki maupun panel riwayat di bawahnya.
enum Liquid {
    static let source = Backdrop.source + """

    float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * f * (f * (f * 6 - 15) + 10);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x),
                   mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }
    float box(float2 p, float2 half_, float r) {
        float2 q = abs(p) - half_ + r;
        return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - r;
    }
    float smin(float a, float b, float k) {
        float h = saturate(0.5 + 0.5 * (b - a) / k);
        return mix(b, a, h) - k * h * (1 - h);
    }
    // MARK: Liquid Glass. Digambar sendiri supaya tampil sama di macOS 14 ke atas.

    // Arah keluar dari tepi kotak membulat.
    float2 boxNormal(float2 p, float2 half_, float r) {
        float2 q = abs(p) - half_ + r;
        float2 n = q.x > 0 && q.y > 0 ? normalize(q) : (q.x > q.y ? float2(1, 0) : float2(0, 1));
        return n * select(float2(-1), float2(1), p >= 0);
    }
    // 0 di tengah kaca, 1 tepat di tepi: seberapa kuat tepinya membelokkan cahaya.
    float lens(float d, float band) {
        float e = saturate(1 + d / band);
        return e * e;
    }
    // Badan kaca bening; tepinya memantulkan bagian latar yang lebih jauh.
    // `back` = latar di titik ini. Di tengah kaca cahayanya tidak berbelok, jadi latarnya tidak dihitung dua kali.
    float3 clearGlass(float2 p, float3 back, float d, float2 n, float band, float3 glass, constant Water &w, texture2d<float> field) {
        float bend = lens(d, band);
        return mix(bend > 0 ? backdrop(p - n * bend * 120, w, field) : back, glass, 0.42);
    }
    // Untuk kanvas tanpa gambar arus.
    float3 clearGlass(float2 p, float3 back, float d, float2 n, float band, float3 glass, constant Water &w) {
        float bend = lens(d, band);
        return mix(bend > 0 ? backdrop(p - n * bend * 120, w) : back, glass, 0.42);
    }
    // Tepi kaca: garis halus, lengkung yang terang di sisi cahaya dan teduh di sisi lain, serta kilau yang
    // paling kuat di kiri atas dan kanan bawah. Merah dan biru sedikit bergeser, seperti cahaya yang terurai.
    float3 glassEdge(float3 color, float3 grid, float d, float2 n, float band, float power) {
        // Di tengah kaca semua hitungan di bawah ini hasilnya nol.
        if (d < -max(band, 2.7)) return color;
        float facing = dot(n, float2(-0.55, -0.835));
        float bend = lens(d, band) * step(d, 0.0);
        color *= 1 - 0.24 * power * bend * saturate(0.25 - facing);
        color += power * 0.11 * bend * saturate(facing + 0.15);
        // Di mode terang garisnya lebih tegas dan kilaunya lebih tipis, supaya bentuknya tetap terbaca.
        float light = step(0.5, grid.g);
        color = mix(color, grid * (1 - 0.14 * light), smoothstep(1.3, 0.2, abs(d)) * mix(0.62, 0.95, light));
        float3 line = smoothstep(1.15, 0.1, abs(d + float3(1.25, 1.0, 0.75)));
        float glint = (1 - 0.45 * light) * (0.10 + 0.80 * pow(abs(facing), 2.6) * (facing > 0 ? 1.0 : 0.62));
        return color + line * glint * power * (1 - color * 0.35);
    }
    // Bayangan lembut di luar kaca.
    float3 glassShadow(float3 color, float d, float2 n) {
        return color * (1 - 0.15 * exp(-d * d / 20) * smoothstep(9.0, 5.0, d) * (0.6 + 0.4 * n.y));
    }

    // MARK: Air di dalam pipa

    // Tinggi rata-rata permukaan air di pipa mendatar, dihitung dari garis tengahnya (positif = ke bawah).
    // Hubungan deras dan kedalaman pipa bundar yang terisi sebagian (Manning, didekati dengan kosinus).
    float waterline(float flow, float thick) {
        float depth = 0.94 * acos(1 - 2 * saturate(flow)) / M_PI_F;
        return (thick - 1.1) * (1 - 2 * depth);
    }
    // Riak halus, -1...1. Tiga gelombang menumpang arus dengan laju dari rumus riak air dangkal,
    // w2 = (g k + s k3 / r) tanh(k h): yang pendek merambat lebih cepat, jadi bentuknya terus berubah.
    float ripple(float s, float shift, float t) {
        float bend = 6.3 * noise(float2((s + shift) * 0.014, 3));
        float at = s + shift;
        return 0.54 * sin(at * 0.075 + bend - 1.2 * t) + 0.31 * sin(at * 0.15 - bend * 0.6 - 3.0 * t) + 0.15 * sin(at * 0.30 + bend * 1.3 - 7.9 * t);
    }
    // Air di satu titik pipa: warna dan seberapa penuh. `s` = jarak dari hulu, `shift` = jarak yang sudah dialirkan,
    // `flow` = derasnya, `thick` = setengah tebal pipa, `t` = jam yang sama di semua kanvas.
    float4 stream(float3 tone, float thick, float across, float s, float shift, float flow, bool level, float t) {
        // Aliran yang mengecil menipis sampai habis, tidak memudar.
        float body = smoothstep(0.0, 0.025, flow), bore = thick - 1.1;
        if (body <= 0) return 0;
        float wave = ripple(s, shift, t), calm = (1 - 0.6 * saturate(flow)) * smoothstep(0.0, 0.22, flow);
        // Pipa mendatar terisi dari dasar; pipa tegak berupa kucuran yang melebar sampai memenuhi pipa.
        float depth = level ? across - waterline(flow, thick) - wave * 1.15 * calm * thick / 6
                            : (bore + 0.4) * sqrt(saturate(flow * 1.2)) + wave * 0.7 * calm - abs(across - wave * 0.6 * calm);
        float cover = smoothstep(-0.8, 0.8, depth) * body;
        if (cover <= 0) return 0;

        // Dua lapis arus dengan kecepatan berbeda yang saling membelokkan. Polanya juga berubah pelan, tidak sekadar bergeser.
        float2 drift = 1.4 * float2(cos(t * 0.2), sin(t * 0.2));
        float slow = noise(float2((s + shift) * 0.020, across * 0.13 + 20) + drift);
        float fast = noise(float2((s + shift * 1.35) * 0.042 + slow * 1.6, across * 0.26 + 50) - drift);
        // Air di tengah pipa lebih cepat daripada yang bergesekan dengan dindingnya.
        float round_ = across / bore, core = saturate(1 - round_ * round_);
        float silk = smoothstep(0.22, 0.80, mix(slow, fast, 0.2 + 0.45 * core));
        float3 c = tone * (0.95 + 0.15 * silk - 0.13 * round_ * round_) + 0.07 * silk * silk;
        // Seutas cahaya yang meliuk mengikuti arus.
        float gleam = across - bore * (1.5 * (slow - 0.5) + (level ? 0.25 : 0.0));
        c += 0.17 * exp(-gleam * gleam / 1.3) * smoothstep(0.40, 0.80, fast);
        if (level) c = mix(c, float3(1), smoothstep(2.0, 0.5, depth) * (0.27 + 0.10 * wave));
        // Gelembung kecil dengan ukuran dan jarak berbeda-beda. Di pipa mendatar ia terapung dekat permukaan.
        float at = (s + shift * 1.1) / 37, seed = hash(float2(floor(at), 47));
        float size = 0.8 + 0.8 * fract(seed * 13.7);
        float lift = level ? depth - size - 1.3 - 1.6 * fract(seed * 7.3) : across - bore * (fract(seed * 7.3) - 0.5);
        float far = length(float2((fract(at) - 0.25 - 0.5 * seed) * 37, lift));
        c += (0.20 * smoothstep(1.0, 0.0, abs(far - size)) + 0.10 * smoothstep(size, 0.0, far)) * step(0.4, seed) * smoothstep(1.2, 2.6, depth);
        return float4(c, cover);
    }

    // Kaca pipa beserta airnya. `turn` = 0 di pipa tegak, 1 di pipa mendatar, dan di antaranya di tikungan.
    // `side` = posisi dari garis tengah pipa tegak (x) dan pipa mendatar (y); `v` dan `h` = air masing-masing.
    float3 joint(float3 color, float3 glass, float3 grid, float thick, float d, float turn, float2 side, float4 v, float4 h) {
        float2 n = normalize(select(float2(-1), float2(1), side >= 0) * float2(1 - turn, turn) + 1e-5);
        if (d > 1.5) return glassShadow(color, d, n);
        color = mix(color, glass, smoothstep(0.6, -0.6, d) * 0.55);
        // Di tikungan kedua air menyatu: kucuran jatuh ke genangan, dan warnanya melebur.
        float wet = max(v.a, h.a);
        if (wet > 0) {
            float fromV = v.a * (1.001 - turn), fromH = h.a * (turn + 0.001);
            color = mix(color, (v.rgb * fromV + h.rgb * fromH) / (fromV + fromH), wet * smoothstep(-0.1, -1.1, d));
        }
        // Kilau panjang di punggung pipa, lalu tepi kacanya.
        float2 gloss = smoothstep(1.6, 0.0, abs(side + thick * 0.45));
        color += 0.10 * mix(gloss.x, gloss.y, turn) * step(d, -0.8);
        return glassEdge(color, grid, d, n, thick * 0.7, 0.8);
    }
    // Satu pipa lurus dengan satu aliran.
    float3 pipe(float3 color, float3 glass, float3 grid, float3 tone, float thick, float d, float across, float s, float shift, float flow, float t) {
        float4 h = d < 0 ? stream(tone, thick, across, s, shift, flow, true, t) : 0;
        return joint(color, glass, grid, thick, d, 1, float2(0, across), 0, h);
    }

    // Pusaran di hilir: lengan spiralnya makin nyata saat makin banyak yang dibuang.
    float3 whirl(float3 color, float2 q, float spin, float total, float3 glass, float3 grid, float3 tone, float3 surface) {
        float r = length(q), angle = atan2(q.y, q.x);
        if (r > 19) return color;
        color = mix(color, glass, smoothstep(15.6, 14.4, r));
        // Air dari pipa masuk dari kiri, melingkar sambil menipis, lalu jatuh ke lubang di tengah.
        float wet = smoothstep(0.0, 0.10, total), hole = 3.4 + 1.2 * total, wall = atan2(q.y, -q.x);
        float turn = wall < 0 ? wall + 2 * M_PI_F : wall;                       // 0 di mulut pipa, searah putaran
        float shore = mix(14.2, hole + 1.5, smoothstep(0.0, 1.0, turn / (2 * M_PI_F)) * (1 - total * 0.7));
        float spiral = 0.5 + 0.5 * sin(angle * 3 + 9 * log(max(r, 1.0)) + spin);
        float pool = smoothstep(0.8, -0.8, r - shore) * wet;
        color = mix(color, tone * (0.62 + 0.38 * smoothstep(hole, 12.0, r)), pool);
        float arms = smoothstep(0.35, 0.95, spiral) * smoothstep(14.5, 11.0, r) * smoothstep(2.0, 6.0, r);
        color = mix(color, mix(grid, tone + 0.22, wet), arms * mix(0.55, 0.75 * pool, wet));
        color = mix(color, surface * 0.30, smoothstep(hole + 1.2, hole - 1.0, r));
        color = glassEdge(color, grid, r - 15, q / max(r, 0.1), 5, 0.7);
        float notch = smoothstep(0.18, 0.30, abs(fract(angle / (2 * M_PI_F) * 12) - 0.5));
        return mix(color, mix(grid, tone, total * 0.8), smoothstep(1.3, 0.5, abs(r - 16.2)) * notch);
    }

    // Chip, sumber airnya. Intinya menyala saat ada beban baru; `lit` = warna aliran terbesarnya.
    float3 chip(float3 color, float2 q, float total, float3 lit, float3 glass, float3 grid, float time) {
        float pins = max(box(q, float2(17, 17), 1), -box(q, float2(12, 12), 1));
        float2 comb = abs(fract(q / 6.0 + 0.5) - 0.5) * 6;
        bool side = abs(q.x) > abs(q.y);
        float tooth = smoothstep(1.4, 0.7, side ? comb.y : comb.x) * step(min(abs(q.x), abs(q.y)), 9.5);
        color = mix(color, mix(grid, lit, total * 0.8), smoothstep(0.5, -0.5, pins) * tooth);
        float shell = box(q, float2(13, 13), 4);
        color = mix(color, glass, smoothstep(0.6, -0.6, shell) * 0.8);
        if (shell < 1.5) color = glassEdge(color, grid, shell, boxNormal(q, float2(13), 4), 5, 0.9);
        float core = box(q, float2(6.5, 6.5), 1.5);
        float pulse = total * (0.8 + 0.2 * sin(time * 7));
        color = mix(color, mix(grid, lit + 0.12, pulse), smoothstep(0.6, -0.6, core));
        color += lit * pulse * 0.35 * exp(-max(core, 0.0) * 0.35) * step(0, core) * step(shell, 0);
        return color;
    }

    // Dua aliran berlawanan arah dalam satu pipa: biru masuk ke Mac, toska keluar. Tebalnya sesuai derasnya.
    float4 twin(float3 blue, float3 teal, float thick, float across, float s, float2 shift, float2 flow, bool level, float least, float t) {
        float share = flow.y / max(flow.x + flow.y, 0.001), full = max(min(flow.x + flow.y, 1.0), least);
        // Biru di sisi atas pipa mendatar; di pipa tegak sisi kanan, supaya tidak bertukar tempat di belokan.
        float border = mix(thick, level ? waterline(full, thick) : -thick, share) + ripple(s, shift.x, t) * 5 * share * (1 - share);
        float lane = smoothstep(-1.0, 1.0, across - border);
        float4 a = lane < 1 ? stream(blue, thick, across, s, shift.x, full, level, t) : 0;
        float4 b = lane > 0 ? stream(teal, thick, across, s, shift.y, full, level, t) : 0;
        return mix(a, b, lane);
    }

    // Ruas pipa dari `Plumbing.swift`; susunannya sama dengan `PipeRun`.
    struct Run { float4 ends, water, path, shape, joining; };
    // Peta dari `PipeMap`: ruas yang bisa terlihat di setiap kotak, satu bit per ruas.
    constant int MAP_COLUMNS = \(PipeMap.columns), MAP_ROWS = \(PipeMap.rows);
    struct Map { float4 area; uint tiles[MAP_COLUMNS * MAP_ROWS]; };

    // Derasnya biru dan toska di jarak `s` dari hulu, dibaca dari air yang sedang berjalan di jalur itu.
    float2 carried(constant Run &run, constant float2 *cells, float s) {
        float2 place = mix(float2(s), run.water.y - s, run.path.xy) / run.joining.w + 1 - run.shape.w;
        place = clamp(place, 0.0, run.joining.z - 1.001);
        int2 i = int2(place) + int(run.water.x);
        float2 f = fract(place), flow = float2(mix(cells[i.x].x, cells[i.x + 1].x, f.x), mix(cells[i.y].y, cells[i.y + 1].y, f.y));
        // Air dari pipa yang bergabung naik bertahap, supaya permukaannya tidak meloncat di pertemuan.
        return max(flow - run.joining.xy * (1 - smoothstep(-6.0, 16.0, s)), 0.0);
    }

    // Menggambar semua ruas sebagai satu instalasi: kaca dan airnya menyatu di sambungan.
    float3 network(float3 color, constant Run *runs, constant float2 *cells, constant Map &map, float2 p, float3 glass, float3 grid, float3 blue, float3 teal, float t) {
        const float THICK = 6;
        int2 tile = clamp(int2((p - float2(0, map.area.x)) * map.area.yz), 0, int2(MAP_COLUMNS, MAP_ROWS) - 1);
        uint nearby = map.tiles[tile.y * MAP_COLUMNS + tile.x];
        if (nearby == 0) return color;
        float2 kinds = 1e3;                 // jarak ke ruas tegak dan mendatar terdekat
        int2 near = -1;
        for (; nearby != 0; nearby &= nearby - 1) {
            int i = ctz(nearby);
            float2 a = runs[i].ends.xy, b = runs[i].ends.zw, at = p - (a + b) / 2, half_ = (b - a) / 2 + THICK;
            if (any(abs(at) > half_ + \(PipeMap.reach - 6))) continue;
            float d = box(at, half_, THICK);
            float collar = runs[i].shape.z;
            if (collar > 0) d = min(d, box(p - float2(a.x, collar < 1.5 ? a.y + 3 : b.y - 5), float2(THICK + 4, 3), 2));
            int kind = runs[i].shape.x > 0.5 ? 1 : 0;
            if (d < kinds[kind]) { kinds[kind] = d; near[kind] = i; }
        }
        float all = smin(kinds.x, kinds.y, 5);
        if (all > 9) return color;
        float4 water[2] = { 0, 0 };
        float2 side = 0;
        float full = 0;                     // isi pipa mendatar
        for (int kind = 0; kind < 2; kind++) {
            if (near[kind] < 0) continue;
            constant Run &run = runs[near[kind]];
            bool level = kind == 1;
            side[kind] = level ? p.y - run.ends.y : p.x - run.ends.x;
            if (all > 0) continue;
            float s = run.path.w + run.path.z * (level ? p.x : p.y);
            float2 flow = carried(run, cells, s);
            if (level) full = max(min(flow.x + flow.y, 1.0), run.shape.y);
            if (kinds[kind] > 0.5) continue;
            water[kind] = twin(blue, teal, THICK, level ? side.y : -side.x, s,
                               run.water.zw, flow, level, run.shape.y, t);
            water[kind].a *= smoothstep(0.5, -0.7, kinds[kind]);
        }
        // Pipa yang turun dari ujung pipa mendatar: airnya melengkung jatuh dari permukaan, tidak menonjol di atasnya.
        if (near.x >= 0 && near.y >= 0 && water[0].a > 0) {
            constant Run &fall = runs[near.x], &pool = runs[near.y];
            if (abs(fall.ends.y - pool.ends.y) < 1) {
                float outward = max(side.x * (fall.ends.x > (pool.ends.x + pool.ends.z) / 2 ? 1 : -1) + 2, 0.0);
                water[0].a *= smoothstep(-0.8, 1.2, side.y - waterline(full, THICK) - outward * outward * 0.09);
                water[1].a *= smoothstep(-0.8, 1.2, side.y - waterline(full, THICK) - outward * outward * 0.09);
            }
        }
        return joint(color, glass, grid, THICK, all, smoothstep(-5.0, 5.0, kinds.x - kinds.y), side, water[0], water[1]);
    }
    """
}
