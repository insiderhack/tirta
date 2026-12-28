enum FlowShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    constant int CAPACITY = \(Frame.capacity);

    struct Scene {
        float4 view;                        // piksel per titik, waktu, lebar, tinggi
        float4 surface, glass, grid, first, second;
        float4 level, travel;               // unduh, unggah, baca, tulis
        float4 timing;                      // pergeseran kolom, jumlah data, lebar zona paket
        float4 plots;                       // x dan lebar grafik jaringan, lalu disk
    };

    vertex float4 fullscreen(uint id [[vertex_id]]) {
        return float4(id == 1 ? 3 : -1, id == 2 ? 3 : -1, 0, 1);
    }
    float hash(float2 p) {
        float3 q = fract(float3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    float noise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3 - 2 * f);
        return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
    }
    float box(float2 p, float2 half_, float r) {
        float2 q = abs(p) - half_ + r;
        return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - r;
    }
    float value(constant float *v, int series, int age) {
        return v[series * CAPACITY + clamp(age, 0, CAPACITY - 1)];
    }

    // Jaringan: pita cahaya. Tinggi pita tepat di nilai data; kilaunya bergerak searah data.
    float3 ribbon(float3 color, constant Scene &s, constant float *v, float back, float step, float d, bool top, float reach) {
        float age = max(back / step - s.timing.x, 0.0);
        int i = int(age), series = top ? 0 : 1;
        if (i >= CAPACITY || value(v, series, i) < 0) return color;
        float a = value(v, series, i), b = max(value(v, series, i + 1), 0.0), f = fract(age);
        float w = f * f * (3 - 2 * f), height = mix(a, b, w) * reach;
        float slope = (b - a) * reach * 6 * f * (1 - f) / step;
        float edge = (height - d) / sqrt(1 + slope * slope);
        float3 tone = top ? s.first.rgb : s.second.rgb;
        float inside = smoothstep(-0.6, 0.6, edge) * smoothstep(0.0, 1.0, height);
        float way = top ? 1 : -1;
        float streak = noise(float2(back * 0.035 - way * s.travel[series] * 4.5, d * 0.22 + series * 40));
        streak = smoothstep(0.45, 0.95, streak);
        color = mix(color, tone, inside * (0.20 + 0.34 * saturate(d / max(height, 1.0)) + 0.40 * streak));
        return mix(color, mix(tone, float3(1), 0.12), smoothstep(1.5, 0.5, abs(edge)) * smoothstep(0.3, 1.2, height));
    }

    // Disk: matriks sel. Tiap kolom memuat dua pembacaan (diambil yang tertinggi), sel teratas menyala sebagian.
    float3 cells(float3 color, constant Scene &s, constant float *v, float back, float step, float d, bool top, float reach) {
        float at = (s.timing.y + s.timing.x) - back / step;
        float bin = floor(at / 2), across = (at / 2 - bin) * 2 * step;
        int newest = int(s.timing.y) - 1, series = top ? 2 : 3;
        int one = newest - int(bin) * 2, two = one - 1;
        float a = one >= 0 && one < CAPACITY ? value(v, series, one) : -1;
        float b = two >= 0 && two < CAPACITY ? value(v, series, two) : -1;
        float amount = max(max(a, b), 0.0);
        float rows = floor(reach / 6), row = floor(d / 6);
        if (row >= rows) return color;
        float2 local = float2(across - step, d - row * 6 - 3);
        float cell = smoothstep(0.5, -0.5, box(local, float2(step - 0.8, 2.2), 1.0));
        float lit = saturate(amount * rows - row);
        float3 tone = top ? s.first.rgb : s.second.rgb;
        float fresh = smoothstep(3.0, 0.0, float(two));
        float flicker = 1 + fresh * 0.35 * (hash(float2(row + 31 * series, floor(s.view.y * 12))) - 0.3);
        float3 on = mix(tone, float3(1), 0.18 * fresh) * flicker;
        color = mix(color, s.glass.rgb, cell * 0.8);
        return mix(color, on, cell * (0.25 + 0.75 * lit) * smoothstep(0.02, 0.08, lit));
    }

    fragment float4 flow(float4 at [[position]], constant Scene &s [[buffer(0)]], constant float *v [[buffer(1)]]) {
        float2 p = at.xy / s.view.x;
        float3 color = s.surface.rgb;
        float mid = floor(s.view.w / 2) + 0.5, reach = mid - 1.5;

        for (int c = 0; c < 2; c++) {
            float left = s.plots[c * 2], width = s.plots[c * 2 + 1], right = left + width;
            if (p.x < left || p.x > right + s.timing.z) continue;
            bool top = p.y < mid;
            float d = abs(p.y - mid);

            if (p.x <= right) {
                float step = width / CAPACITY, back = right - p.x;
                color = mix(color, s.grid.rgb, smoothstep(1.0, 0.3, abs(d - reach)) * 0.7);
                color = c == 0 ? ribbon(color, s, v, back, step, d, top, reach) : cells(color, s, v, back, step, d, top, reach);
                color = mix(color, s.grid.rgb, smoothstep(1.0, 0.3, d));
                continue;
            }

            // Zona langsung: paket terbang dari atau ke ikon, sesuai arah data yang sebenarnya.
            float2 port = float2(right + s.timing.z - 18, mid);
            float ring = length(p - port);
            for (int lane = 0; lane < 2; lane++) {
                int series = c * 2 + lane;
                float3 tone = lane == 0 ? s.first.rgb : s.second.rgb;
                float side = lane == 0 ? -1 : 1, level = s.level[series];
                float start = right + 2, end = port.x - 17;
                float u = (p.x - start) / (end - start);
                float spread = reach * 0.52;
                float path = mid + side * mix(spread, 5.0, smoothstep(0.0, 1.0, saturate(u)));
                if (u > -0.1 && u < 1.1) color = mix(color, s.grid.rgb, smoothstep(0.9, 0.2, abs(p.y - path)) * 0.55 * smoothstep(-0.05, 0.02, u) * smoothstep(1.05, 0.98, u));
                if (level < 0.01) continue;
                for (int k = 0; k < 9; k++) {
                    float seed = hash(float2(k * 7.3, series + 2.0));
                    float show = saturate(level * 9.5 - k);
                    if (show <= 0) break;
                    float t = fract(s.travel[series] + k * 0.618 + seed * 0.1);
                    // Masuk ke Mac = menjauhi ikon menuju grafik; keluar = sebaliknya.
                    float q = lane == 0 ? 1 - t : t;
                    float fade = smoothstep(0.0, 0.14, t) * smoothstep(1.0, 0.86, t) * show;
                    float2 dot_ = float2(mix(start, end, q), mid + side * mix(spread, 5.0, smoothstep(0.0, 1.0, q)) + (seed - 0.5) * 5 * (1 - q));
                    float2 r = p - dot_;
                    float size = 1.3 + 1.5 * level * (0.6 + 0.6 * seed);
                    float body = c == 0 ? length(r) - size : box(r, float2(size), 0.6);
                    float trail = (lane == 0 ? r.x : -r.x) / 13;
                    float tail = trail > 0 && trail < 1 ? (1 - trail) * smoothstep(size, 0.0, abs(r.y)) * 0.45 : 0;
                    color = mix(color, tone, max(smoothstep(0.6, -0.6, body), tail) * fade);
                }
            }
            float busy = max(s.level[c * 2], s.level[c * 2 + 1]);
            float3 lead = s.level[c * 2] >= s.level[c * 2 + 1] ? s.first.rgb : s.second.rgb;
            color = mix(color, s.glass.rgb, smoothstep(16.6, 15.4, ring));
            color = mix(color, mix(s.grid.rgb, lead, saturate(busy * 1.6)), smoothstep(1.3, 0.4, abs(ring - 16)));
        }
        return float4(color, 1);
    }
    """
}
