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
    float3 clearGlass(float2 p, float d, float2 n, float band, float3 glass, constant Water &w) {
        return mix(backdrop(p - n * lens(d, band) * 120, w), glass, 0.42);
    }
    // Tepi kaca: garis halus, lengkung yang terang di sisi cahaya dan teduh di sisi lain, serta kilau yang
    // paling kuat di kiri atas dan kanan bawah. Merah dan biru sedikit bergeser, seperti cahaya yang terurai.
    float3 glassEdge(float3 color, float3 grid, float d, float2 n, float band, float power) {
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

    // Tinggi rata-rata permukaan air di pipa mendatar, dihitung dari garis tengahnya (positif = ke bawah).
    float waterline(float flow, float thick) {
        return mix((thick - 1.1) * 0.75, -(thick - 1.1) * 0.62, saturate(flow * 1.15));
    }
    // Pipa kaca dengan cairan di dalamnya. `along` = posisi searah aliran, `flow` = derasnya, `thick` = setengah tebal pipa.
    float3 pipe(float3 color, float3 glass, float3 grid, float3 tone, float thick, float d, float across, float along, float flow, bool level, bool mirrored = false) {
        float2 n = level ? float2(0, sign(across)) : float2(mirrored ? -sign(across) : sign(across), 0);
        if (d > 1.5) return glassShadow(color, d, n);
        color = mix(color, glass, smoothstep(0.6, -0.6, d) * 0.55);
        float body = smoothstep(0.02, 0.30, flow);
        if (body > 0 && d < 0) {
            float bore = thick - 1.1;
            float swell = noise(float2(along * 0.030, 3)) - 0.5, chop = noise(float2(along * 0.085, 9)) - 0.5;
            // Pipa mendatar terisi dari dasar dengan permukaan beriak; pipa tegak terisi dari tengah.
            float brim = waterline(flow, thick) + (swell * 3.6 + chop * 1.8) * (1 - 0.45 * flow) * thick / 6;
            float depth = level ? across - brim : mix(1.4, bore, saturate(flow * 1.1 + swell * 0.5)) - abs(across);
            float fluid = smoothstep(-0.6, 0.6, depth);
            float3 c = tone * (1.04 - 0.16 * saturate(abs(across) / bore));
            // Guratan cahaya memanjang searah aliran, dan garis terang di permukaan.
            float streak = smoothstep(0.52, 0.86, noise(float2(along * 0.035, across * 0.42 + 20)));
            c += 0.20 * streak;
            if (level) c = mix(c, float3(1), smoothstep(1.7, 0.5, depth) * 0.42);
            // Gelembung kecil yang ikut hanyut.
            float cell = floor(along / 23), seed = hash(float2(cell, 47));
            float2 bead = float2((fract(along / 23) - 0.3 - 0.4 * seed) * 23, across - bore * (0.15 + 0.55 * seed));
            c += 0.34 * smoothstep(0.9, 0.2, abs(length(bead) - 1.3)) * step(0.45, seed) * smoothstep(1.0, 2.4, depth);
            color = mix(color, c, fluid * body);
        }
        // Kilau panjang di punggung pipa, lalu tepi kacanya.
        color += 0.10 * smoothstep(1.5, 0.0, abs((mirrored ? -across : across) + thick * 0.45)) * step(d, -0.8);
        return glassEdge(color, grid, d, n, thick * 0.7, 0.8);
    }

    // Satu pipa, dua aliran berlawanan arah: biru masuk ke Mac, toska keluar. Tebalnya sesuai derasnya.
    // `along` = posisi pada pola air untuk masing-masing aliran.
    float3 twin(float3 color, float3 glass, float3 grid, float3 blue, float3 teal, float thick, float d, float across,
                float2 along, float2 flow, bool level, float least) {
        float share = flow.y / max(flow.x + flow.y, 0.001), full = max(min(flow.x + flow.y, 1.0), least);
        // Biru di sisi atas pipa mendatar; di pipa tegak sisi kanan, supaya tidak bertukar tempat di belokan.
        float border = mix(thick, level ? waterline(full, thick) : -thick, share) + (noise(float2(along.x * 0.05, 31)) - 0.5) * 10 * share * (1 - share);
        float lane = smoothstep(-0.7, 0.7, across - border);
        return pipe(color, glass, grid, mix(blue, teal, lane), thick, d, across, lane > 0.5 ? along.y : along.x,
                    full, level, !level);
    }

    // Ruas pipa dari `Plumbing.swift`; susunannya sama dengan `PipeRun`.
    struct Run { float4 ends, water, before, shape; };

    // Menggambar semua ruas sebagai satu instalasi: kacanya menyatu di sambungan, airnya mengikuti ruas terdekat.
    float3 network(float3 color, constant Run *runs, int count, float2 p, float3 glass, float3 grid, float3 blue, float3 teal) {
        const float THICK = 6;
        float2 kinds = 1e3;                 // tegak dan mendatar dipisah: hanya sikunya yang dilengkungkan
        float best = 1e3;
        int near = -1;
        for (int i = 0; i < count; i++) {
            float2 a = runs[i].ends.xy, b = runs[i].ends.zw, at = p - (a + b) / 2, half_ = (b - a) / 2 + THICK;
            if (any(abs(at) > half_ + 14)) continue;
            float d = box(at, half_, THICK);
            float collar = runs[i].shape.z;
            if (collar > 0) d = min(d, box(p - float2(a.x, collar < 1.5 ? a.y + 3 : b.y - 5), float2(THICK + 4, 3), 2));
            if (runs[i].shape.x > 0.5) kinds.y = min(kinds.y, d); else kinds.x = min(kinds.x, d);
            if (d < best) { best = d; near = i; }
        }
        float all = smin(kinds.x, kinds.y, 5);
        if (near < 0 || all > 9) return color;
        constant Run &run = runs[near];
        bool level = run.shape.x > 0.5;
        float2 flow = mix(run.before.xy, run.water.xy, level ? smoothstep(-6.0, 16.0, p.x - run.ends.x) : 1.0);
        return twin(color, glass, grid, blue, teal, THICK, all, level ? p.y - run.ends.y : run.ends.x - p.x,
                    (level ? p.x : p.y) + run.water.zw, flow, level, run.shape.y);
    }
    """
}
