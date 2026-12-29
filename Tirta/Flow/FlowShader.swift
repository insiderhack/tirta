/// Panel bawah: akuarium riwayat CPU, kanal jaringan, dan rak tabung disk. Semuanya wadah kaca yang sama dengan tangki.
enum FlowShader {
    static let source = Liquid.source + """

    constant int CAPACITY = \(Frame.capacity);
    constant int PER_TUBE = 3;              // pembacaan per tabung disk

    struct Scene {
        float4 view;                        // piksel per titik, waktu, lebar, tinggi
        float4 surface, glass, grid, first, second;
        float4 level, travel;               // unduh, unggah, baca, tulis
        float4 timing;                      // pergeseran kolom, jumlah data, lebar zona pipa
        float4 lefts, widths;               // letak wadah: CPU, jaringan, disk
        float4 place;                       // atas dan tinggi wadah, jarak alir dan deras aliran CPU
        float4 sink;                        // pusaran: x, y, putaran, derasnya
        float4 rack;                        // rak thread: x, lebar, jumlah thread, jumlah baris
        float4 peak;                        // titik tertinggi riwayat CPU: umur data, nilai
    };

    float value(constant float *v, int series, int age) {
        return v[series * CAPACITY + clamp(age, 0, CAPACITY - 1)];
    }

    // Isi air: badan, bias cahaya, gelembung hanyut, dan kilau permukaan. `edge` = jarak ke permukaan, `depth` = kedalaman tegak lurus ke bawah.
    float3 fill(float3 color, float3 tone, float edge, float depth, float2 at, float2 drift, float time, float bubbles) {
        float cover = smoothstep(-0.6, 0.6, edge);
        if (cover <= 0) return color;
        float2 w = (at - drift) * 0.03;
        float3 c = tone * (0.93 + 0.13 * noise(w + 1.5 * noise(w * 1.3 + time * 0.12)));
        float2 cell = (at - drift) / 21, id = floor(cell);
        float seed = hash(id + 3);
        if (seed < bubbles) {
            float radius = 0.9 + 1.9 * hash(id + 17);
            float2 spot = 0.25 + 0.5 * float2(hash(id + 31), hash(id + 47));
            float ring = length((cell - id - spot) * 21) - radius;
            c += 0.32 * smoothstep(0.9, 0.1, abs(ring)) * smoothstep(radius + 0.5, radius + 4, depth);
        }
        c = mix(c, float3(1), smoothstep(2.3, 0.6, edge) * 0.42 + 0.10 * exp(-max(depth, 0.0) * 0.16));
        return mix(color, c, cover);
    }

    // Permukaan air yang tingginya tepat di nilai data. Mundur satu data: nilai terbaru meluncur masuk dari kanan.
    float2 surfaceDepth(constant Scene &s, constant float *v, int series, float back, float step, float d, float reach) {
        float age = back / step + 1 - s.timing.x;
        int i = max(int(age), 0);
        if (i >= CAPACITY || value(v, series, i) < 0) return float2(-9);
        float a = value(v, series, i), b = max(value(v, series, i + 1), 0.0), f = saturate(age - i);
        float w = f * f * (3 - 2 * f), height = mix(a, b, w) * reach;
        float slope = (b - a) * reach * 6 * f * (1 - f) / step;
        float ripple = min(height * 0.1, 0.6) * sin(back * 0.11 + s.view.y * 1.7 + series);
        float depth = height + ripple - d;
        return height < 0.4 ? float2(-9) : float2(depth / sqrt(1 + slope * slope), depth);
    }

    // Satu tabung memuat beberapa pembacaan (diambil yang tertinggi) dan terisi pelan saat datanya datang.
    float3 tubes(float3 color, constant Scene &s, constant float *v, float back, float step, float d, bool top, float reach) {
        float at = s.timing.y + s.timing.x - 1 - back / step;
        float bin = floor(at / PER_TUBE), pitch = step * PER_TUBE;
        float x = (at / PER_TUBE - bin - 0.5) * pitch, half_ = pitch / 2 - 1.1;
        int newest = int(s.timing.y) - 1, series = top ? 3 : 4;
        float amount = 0;
        for (int k = 0; k < PER_TUBE; k++) {
            int age = newest - (int(bin) * PER_TUBE + k);
            if (age < 0 || age >= CAPACITY) continue;
            amount = max(amount, max(value(v, series, age), 0.0) * (age == 0 ? smoothstep(0.0, 0.8, s.timing.x) : 1.0));
        }
        float room = reach - 3;
        // Tabung kaca: menempel di garis tengah, membulat di ujungnya.
        float shell = box(float2(x, d), float2(half_, room), half_);
        color = mix(color, s.surface.rgb, smoothstep(0.6, -0.6, shell) * 0.30);
        if (amount > 0.002) {
            float height = max(amount * room, 2.0);
            float curve = 1.3 * (x * x) / (half_ * half_);          // permukaan melengkung di dinding tabung
            float3 tone = top ? s.first.rgb : s.second.rgb;
            tone *= 1.04 - 0.16 * smoothstep(0.0, half_, x);
            float inside = smoothstep(0.5, -0.5, shell + 0.7);
            float deep = height + curve - d;
            float3 wet = fill(color, tone, deep, deep, float2(bin * 40 + x, d), float2(0, (top ? 1 : -1) * s.view.y * 7), s.view.y, 0.4);
            color = mix(color, wet, inside);
        }
        color += 0.09 * smoothstep(1.0, 0.1, abs(x + half_ * 0.42)) * smoothstep(0.0, -1.5, shell);
        float2 n = boxNormal(float2(x, d), float2(half_, room), half_);
        return shell < 1.2 ? glassEdge(color, s.grid.rgb, shell, float2(n.x, top ? -n.y : n.y), 2.5, 0.5) : color;
    }

    // Rak thread: satu tabung untuk setiap thread CPU, terisi sesuai bebannya saat ini.
    float3 threads(float3 color, float3 behind, constant Scene &s, constant float *load, float2 p, constant Water &water) {
        float left = s.rack.x, width = s.rack.y, high = s.place.y, aquarium = s.lefts.x + s.widths.x;
        if (s.rack.z < 1 || p.x < aquarium - 6 || p.x > left + width + 9) return color;
        // Pipa pendek yang meneruskan air dari rak ke riwayat.
        if (p.x < left + 4) {
            float across = p.y - (high - 22);
            float d = abs(across) - 5;
            d = min(d, box(float2(p.x - aquarium - 1, across), float2(3, 8), 2));
            d = min(d, box(float2(p.x - left + 1, across), float2(3, 8), 2));
            if (d < 9) color = pipe(color, s.glass.rgb, s.grid.rgb, s.first.rgb, 5, d, across, p.x, s.place.z, s.place.w, water.place.z);
        }
        float2 size = float2(width, high - 2) / 2, center = p - float2(left + width / 2, high / 2);
        float shell = box(center, size, 16);
        if (shell > 9) return color;
        float2 n = boxNormal(center, size, 16);
        if (shell > 1.5) return glassShadow(color, shell, n);
        float3 body = clearGlass(p + float2(0, s.place.x), behind, shell, n, 11, s.glass.rgb, water);

        float rows = s.rack.w, columns = ceil(s.rack.z / rows);
        float2 inner = float2(width - 14, high - 16), cell = inner / float2(columns, rows);
        float2 q = p - float2(left + 7, 8), id = floor(q / cell);
        float index = id.y * columns + id.x;
        if (all(id >= 0) && id.x < columns && id.y < rows && index < s.rack.z) {
            float2 half_ = cell / 2 - float2(min(1.0, cell.x * 0.14), 1.5), at = q - (id + 0.5) * cell;
            float round_ = min(half_.x, 7.0), tube = box(at, half_, round_);
            body = mix(body, s.surface.rgb, smoothstep(0.6, -0.6, tube) * 0.35);
            float amount = load[int(index)], bottom = half_.y - at.y;
            if (amount > 0.004) {
                float height = max(amount * half_.y * 2, 2.0) + 1.2 * (at.x * at.x) / (half_.x * half_.x)
                             + 0.5 * sin(s.view.y * 2.1 + index * 1.7) * smoothstep(0.02, 0.2, amount);
                float3 tone = s.first.rgb * (1.04 - 0.16 * smoothstep(0.0, half_.x, at.x));
                float3 wet = fill(body, tone, height - bottom, height - bottom, float2(index * 40 + at.x, p.y),
                                  float2(0, -s.view.y * (6 + 26 * amount)), s.view.y, 0.15 + 0.5 * amount);
                body = mix(body, wet, smoothstep(0.5, -0.5, tube + 0.7));
            }
            body += 0.09 * smoothstep(1.0, 0.1, abs(at.x + half_.x * 0.42)) * smoothstep(0.0, -1.5, tube);
            if (tube < 1.2) body = glassEdge(body, s.grid.rgb, tube, boxNormal(at, half_, round_), 2.5, 0.5);
        }
        body = glassEdge(body, s.grid.rgb, shell, n, 11, 1);
        return mix(color, body, smoothstep(0.9, -0.3, shell));
    }

    // Pelampung di titik tertinggi riwayat, dengan garis putus-putus setinggi itu.
    float3 buoy(float3 color, constant Scene &s, float back, float step, float height, float full, float width) {
        if (s.peak.y < 0.02) return color;
        float2 at = float2(clamp((s.peak.x - 1 + s.timing.x) * step, 9.0, width - 9), min(s.peak.y * full, full - 8));
        float dash = smoothstep(0.8, 0.2, abs(height - at.y)) * smoothstep(0.55, 0.45, fract(back / 6));
        float r = length(float2(back, height + 0.8 * sin(s.view.y * 1.7)) - at);
        color = mix(color, mix(s.grid.rgb, float3(1), 0.35), dash * 0.7 * smoothstep(5.0, 7.0, r));
        color = mix(color, s.surface.rgb, smoothstep(5.6, 4.6, r));
        return mix(color, mix(s.first.rgb, float3(1), 0.55), smoothstep(3.4, 2.4, r));
    }

    // Pusaran di hilir: lengan spiralnya makin nyata saat makin banyak yang dibuang.
    float3 whirl(float3 color, constant Scene &s, float2 p) {
        float2 q = p - s.sink.xy;
        float r = length(q), angle = atan2(q.y, q.x), total = s.sink.w;
        if (r > 19) return color;
        color = mix(color, s.glass.rgb, smoothstep(15.6, 14.4, r));
        // Air dari pipa masuk dari kiri, melingkar sambil menipis, lalu jatuh ke lubang di tengah.
        float wet = smoothstep(0.0, 0.10, total), hole = 3.4 + 1.2 * total, wall = atan2(q.y, -q.x);
        float turn = wall < 0 ? wall + 2 * M_PI_F : wall;                       // 0 di mulut pipa, searah putaran
        float shore = mix(14.2, hole + 1.5, smoothstep(0.0, 1.0, turn / (2 * M_PI_F)) * (1 - total * 0.7));
        float spiral = 0.5 + 0.5 * sin(angle * 3 + 9 * log(max(r, 1.0)) + s.sink.z);
        float pool = smoothstep(0.8, -0.8, r - shore) * wet;
        color = mix(color, s.first.rgb * (0.62 + 0.38 * smoothstep(hole, 12.0, r)), pool);
        float arms = smoothstep(0.35, 0.95, spiral) * smoothstep(14.5, 11.0, r) * smoothstep(2.0, 6.0, r);
        color = mix(color, mix(s.grid.rgb, s.first.rgb + 0.22, wet), arms * mix(0.55, 0.75 * pool, wet));
        color = mix(color, s.surface.rgb * 0.30, smoothstep(hole + 1.2, hole - 1.0, r));
        color = glassEdge(color, s.grid.rgb, r - 15, q / max(r, 0.1), 5, 0.7);
        float notch = smoothstep(0.18, 0.30, abs(fract(angle / (2 * M_PI_F) * 12) - 0.5));
        return mix(color, mix(s.grid.rgb, s.first.rgb, total * 0.8), smoothstep(1.3, 0.5, abs(r - 16.2)) * notch);
    }

    fragment float4 flow(float4 at [[position]], constant Scene &s [[buffer(0)]], constant float *v [[buffer(1)]],
                         constant Water &water [[buffer(2)]], constant float *load [[buffer(3)]],
                         constant Run *runs [[buffer(4)]], constant float2 *cells [[buffer(5)]],
                         constant Map &map [[buffer(6)]]) {
        float2 p = at.xy / s.view.x;
        float3 behind = backdrop(p, water), color = behind;
        float mid = floor(s.place.y / 2) + 0.5, reach = mid - 1.5, time = s.view.y;
        color = network(color, runs, cells, map, p, s.glass.rgb, s.grid.rgb, s.first.rgb, s.second.rgb, water.place.z);
        color = whirl(color, s, p);
        p.y -= s.place.x;                   // mulai sini y dihitung dari atas wadah
        if (p.y < -9) return float4(color, 1);
        color = threads(color, behind, s, load, p, water);

        for (int c = 0; c < 3; c++) {
            float left = s.lefts[c], width = s.widths[c], right = left + width;
            if (p.x < left - 9 || p.x > right + (c > 0 ? s.timing.z + 9 : 9.0)) continue;
            bool top = p.y < mid;
            float d = abs(p.y - mid);

            // Pipa kaca antara wadah dan ikonnya. Airnya mengalir searah data yang sebenarnya.
            if (c > 0 && p.x > right - 4) {
                float2 port = float2(right + s.timing.z - \(FlowLayout.edge), mid);
                float start = right, end = port.x - 8, u = saturate((p.x - start) / (end - start));
                float spread = reach * 0.52, ease = u * u * (3 - 2 * u);
                int lane = top ? 0 : 1, series = (c - 1) * 2 + lane;
                float side = top ? -1 : 1;
                float path = mid + side * mix(spread, 5.5, ease);
                float bend = side * (5.5 - spread) * 6 * u * (1 - u) / (end - start);
                float across = (p.y - path) / sqrt(1 + bend * bend);
                if (p.x < end + 2 && abs(across) < 14) {
                    float body = max(abs(across) - 5, p.x - end);
                    float collar = box(float2(p.x - right - 1, p.y - path), float2(3, 8), 2);
                    color = pipe(color, s.glass.rgb, s.grid.rgb, top ? s.first.rgb : s.second.rgb, 5,
                                 min(body, collar), across, p.x, (top ? 1 : -1) * s.travel[series], s.level[series], water.place.z);
                }
                float ring = length(p - port);
                float busy = max(s.level[(c - 1) * 2], s.level[(c - 1) * 2 + 1]);
                float3 lead = s.level[(c - 1) * 2] >= s.level[(c - 1) * 2 + 1] ? s.first.rgb : s.second.rgb;
                float2 out_ = (p - port) / max(ring, 0.1);
                if (ring < 27) {
                    if (ring > 18) color = glassShadow(color, ring - 17, out_);
                    color = mix(color, clearGlass(p + float2(0, s.place.x), behind, ring - 17, out_, 7, s.glass.rgb, water), smoothstep(17.6, 16.4, ring));
                    color = mix(color, lead, saturate(busy * 1.6) * lens(ring - 17, 5) * step(ring, 17.0) * 0.75);
                    if (ring < 18.5) color = glassEdge(color, mix(s.grid.rgb, lead, saturate(busy * 1.6)), ring - 17, out_, 6, 1);
                }
            }

            float2 size = float2(width, s.place.y - 2) / 2;
            float2 center = p - float2(left + width / 2, s.place.y / 2);
            float shell = box(center, size, 16);
            if (shell > 9) continue;
            float2 n = boxNormal(center, size, 16);
            if (shell > 1.5) { color = glassShadow(color, shell, n); continue; }
            float3 body = clearGlass(p + float2(0, s.place.x), behind, shell, n, 11, s.glass.rgb, water);
            float step = width / CAPACITY, back = right - p.x;
            if (c == 0) {
                float height = s.place.y - 1.5 - p.y, full = s.place.y - 3;
                float quarter = height / full * 4, line = abs(quarter - round(quarter)) * full / 4;
                if (round(quarter) > 0 && round(quarter) < 4) body = mix(body, s.grid.rgb, smoothstep(0.9, 0.3, line) * (round(quarter) == 2 ? 0.9 : 0.45));
                float2 depth = surfaceDepth(s, v, 0, back, step, height, full);
                body = fill(body, s.first.rgb, depth.x, depth.y, p, float2(0, -time * 9), time, 0.30);
                body = buoy(body, s, back, step, height, full, width);
            } else if (c == 1) {
                int lane = top ? 0 : 1;
                float2 depth = surfaceDepth(s, v, 1 + lane, back, step, d, reach);
                body = fill(body, top ? s.first.rgb : s.second.rgb, depth.x, depth.y, p + float2(0, top ? 0 : 900),
                            float2((top ? -1 : 1) * s.travel[lane], 0), time, 0.42);
                body = mix(body, s.grid.rgb, smoothstep(1.1, 0.3, d));
            } else {
                body = tubes(body, s, v, back, step, d, top, reach);
                body = mix(body, s.grid.rgb, smoothstep(1.1, 0.3, d));
            }
            // Pantulan memanjang di bawah tepi atas.
            float wide = saturate((p.x - left) / width);
            body += 0.07 * smoothstep(4.0, 6.0, p.y) * smoothstep(12.0, 7.0, p.y) * smoothstep(0.02, 0.2, wide) * smoothstep(0.98, 0.7, wide);
            body = glassEdge(body, s.grid.rgb, shell, n, 11, 1);
            color = mix(color, body, smoothstep(0.9, -0.3, shell));
        }
        return float4(color, 1);
    }
    """
}
