import Metal

/// Kode Metal untuk tangki, pipa, dan gelembung. Dikompilasi saat app dibuka sehingga Xcode
/// tidak perlu Metal Toolchain tambahan.
///
/// Kanvasnya digambar dalam tiga jalur mendatar: pipa pemasok di atas, tangki di tengah, pipa buang di bawah.
/// Setiap jalur memakai shader yang hanya memuat bagiannya sendiri, karena GPU jauh lebih lambat menjalankan shader besar.
enum TankShader {
    /// Isi setiap jalur dari atas ke bawah, sesuai `HAS_SUPPLY` dan `HAS_DRAINS` di shader.
    static let bands = [(supply: true, drains: false), (supply: false, drains: false), (supply: false, drains: true)]

    /// Baris piksel setiap jalur. `roof` dan `base` = atas dan dasar tangki dalam titik.
    static func rows(roof: CGFloat, base: CGFloat, scale: CGFloat, height: Int) -> [Range<Int>] {
        let first = min(max(Int(((roof + 9) * scale).rounded(.up)), 0), height)
        let last = min(max(Int(((base - 1) * scale).rounded(.down)), first), height)
        return [0..<first, first..<last, last..<height]
    }

    static func constants(_ band: (supply: Bool, drains: Bool)) -> MTLFunctionConstantValues {
        let values = MTLFunctionConstantValues()
        var band = band
        values.setConstantValue(&band.supply, type: .bool, index: 0)
        values.setConstantValue(&band.drains, type: .bool, index: 1)
        return values
    }

    static let source = Liquid.source + """

    constant bool HAS_SUPPLY [[function_constant(0)]], HAS_DRAINS [[function_constant(1)]];
    constant int COLUMNS = \(FluidSimulation.columns);
    constant float PLATE = \(TankLayout.plate), PLATE_WIDTH = \(TankLayout.plateWidth), COOLING = \(TankLayout.coolingWidth);
    constant float SUPPLY = \(TankLayout.supply), PORT = \(TankLayout.port);

    constant float CORNER = \(TankLayout.corner);
    constant float PIPE = 6;                        // setengah tebal pipa
    constant float FALL_SPEED = \(Fall.speed), GRAVITY = \(Fall.gravity), PIPE_SPEED = \(Fall.pipeSpeed);
    constant float RATE = \(Fall.rate);
    constant float BEAD_NECK = 2.2, BEAD_RATE = FALL_SPEED / (9.02 * BEAD_NECK);    // butiran per detik di pancuran tipis
    constant int SAMPLES = \(Fall.samples);

    struct Tank { float4 rect; float4 info; };      // info: indeks lapisan pertama, jumlah lapisan, redup, deras di permukaan
    struct Scene {
        float4 view;                                // piksel per titik, waktu, lebar, tinggi
        float4 surface, glass, grid, liquid;
        float4 inflow, outflow;                     // per tangki, 0...1
        float4 travel;                              // jarak alir pipa atas
        float4 link;                                // pipa swap: derasnya, jarak alir; umur data aliran terbaru
        float4 hot;                                 // warna aliran ke CPU dan memori
        float4 second;                              // warna aliran keluar
        float4 cooling;                             // papan suhu, papan kipas (ada = 1), putaran kipas, jumlah papan baterai dan daya
        Tank tanks[5];                              // empat utama, lalu swap
    };
    struct Layer { float4 value; float4 color; };   // value.x = batas atas (0...1), value.z = sorotan
    struct Sprite { float4 place; float4 color; float4 motion; };  // x, y, radius, alpha; color.w = jenis
    struct Vertex { float4 position [[position]]; float2 local; float radius; float alpha; float4 color; };

    // Interpolasi Catmull-Rom supaya permukaan air tidak terlihat bersegi.
    float wave(constant float *h, float u) {
        float x = saturate(u) * (COLUMNS - 1);
        int i = min(int(x), COLUMNS - 2);
        float f = x - i, a = h[max(i - 1, 0)], b = h[i], c = h[i + 1], d = h[min(i + 2, COLUMNS - 1)];
        return b + 0.5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)));
    }

    // Derasnya pipa masuk tangki `t`, `lag` detik yang lalu.
    float past(constant float *flows, constant Scene &s, int t, float lag) {
        float x = clamp(lag * RATE - s.link.z, 0.0, SAMPLES - 1.001);
        int i = int(x);
        return mix(flows[t * SAMPLES + i], flows[t * SAMPLES + i + 1], x - i);
    }
    // Papan angka dari kaca, digantung di pipa pemasok dengan dua braket.
    float3 plates(float3 color, float3 back, constant Scene &s, float2 p, constant Water &water) {
        for (int t = 0; t < 9; t++) {
            // Papan tanpa tangki: suhu dan kipas di kanan CPU, baterai dan daya di kanan memori.
            bool extra = t > 4, power = t > 6;
            if (power ? s.cooling.w < t - 6.5 : extra && s.cooling[t - 5] < 0.5) continue;
            float4 host = s.tanks[power ? 1 : 0].rect;
            float width = extra ? COOLING : max(s.tanks[t].rect.z, PLATE_WIDTH);
            float middle = extra ? host.x + host.z + 8 + (power ? t - 7 : t - 5) * (COOLING + 8) + COOLING / 2
                                 : s.tanks[t].rect.x + s.tanks[t].rect.z / 2;
            float2 half_ = float2(width, PLATE - 1) / 2, at = p - float2(middle, 1 + half_.y);
            float d = box(at, half_, 14);
            if (abs(at.x) > half_.x + 9) continue;
            float solid = !extra && s.tanks[t].info.z > 0.5 ? 0.55 : 1.0;     // swap yang tidak terpakai diredupkan
            // Pipa berakhir di tengah tangki penyimpanan, jadi braket kanannya ikut bergeser.
            float grip = t == 3 ? abs(at.x + half_.x * 0.38) - half_.x * 0.3 : abs(at.x) - half_.x * 0.55;
            float bracket = box(float2(grip, p.y - (PLATE + SUPPLY) / 2), float2(2.5, (SUPPLY - PLATE) / 2 + 1), 1);
            color = mix(color, s.grid.rgb, smoothstep(0.6, -0.6, bracket) * solid);
            if (d > 9) continue;
            float2 n = boxNormal(at, half_, 14);
            if (d > 1.5) { color = mix(color, glassShadow(color, d, n), solid); continue; }
            float3 body = clearGlass(p, back, d, n, 11, s.glass.rgb, water);
            if (t == 6) {
                // Baling-baling redup di belakang angkanya, berputar sesuai kecepatan kipas.
                float2 q = at - float2(half_.x - 22, 2);
                float r = length(q), blade = cos(atan2(q.y, q.x) * 5 - s.cooling.z * 5 + r * 0.11);
                float shape = smoothstep(-0.15, 0.25, blade) * smoothstep(26.0, 24.0, r) * smoothstep(4.0, 6.0, r);
                body = mix(body, s.grid.rgb, max(shape * 0.55, 0.5 * smoothstep(1.2, 0.2, abs(r - 28))));
            }
            float wide = saturate(at.x / half_.x * 0.5 + 0.5);
            body += 0.06 * smoothstep(4.0, 6.0, p.y) * smoothstep(12.0, 7.0, p.y) * smoothstep(0.02, 0.2, wide) * smoothstep(0.98, 0.7, wide);
            body = glassEdge(body, s.grid.rgb, d, n, 11, 1);
            color = mix(color, body, smoothstep(0.9, -0.3, d) * solid);
        }
        return color;
    }

    fragment float4 tanks(float4 at [[position]], constant Scene &s [[buffer(0)]],
                          constant Layer *layers [[buffer(1)]], constant float *heights [[buffer(2)]],
                          constant Water &water [[buffer(3)]], constant float *flows [[buffer(4)]],
                          constant Run *runs [[buffer(5)]], constant float2 *cells [[buffer(6)]],
                          constant Map &map [[buffer(7)]]) {
        float2 p = at.xy / s.view.x;
        float time = s.view.y;
        float3 back = backdrop(p, water), color = back;
        float4 r0 = s.tanks[0].rect;
        float roof = r0.y, base = r0.y + r0.w;

        // Garis skala 0, 25, 50, 75, 100% menembus semua tangki supaya tingginya bisa dibandingkan.
        float mark = (base - p.y) / r0.w * 4;
        if (mark > -0.1 && mark < 4.1 && p.x > r0.x - 6) {
            float d = abs(mark - round(mark)) * r0.w / 4;
            color = mix(color, s.grid.rgb, smoothstep(0.9, 0.3, d) * (fmod(round(mark), 2.0) == 0 ? 1.0 : 0.5));
        }

        // Pipa bawah; y = 0 di dasar kanvas ini, sama dengan di kanvas panel.
        if (HAS_DRAINS && p.y > base - 1) color = network(color, runs, cells, map, p - float2(0, s.view.w), s.glass.rgb, s.grid.rgb, s.liquid.rgb, s.second.rgb, water.place.z);

        if (HAS_SUPPLY && p.y < SUPPLY) color = plates(color, back, s, p, water);

        // Pipa pemasok di atas.
        if (HAS_SUPPLY && p.y < roof + 9) {
            float line = SUPPLY;
            float last = s.tanks[3].rect.x + s.tanks[3].rect.z / 2;
            float trunk = box(p - float2((PORT + last) / 2, line), float2((last - PORT) / 2 + PIPE, PIPE), PIPE);
            float drop = 1e3, dropFlow = 0, dropX = 0;
            float hot = 0, cold = 0;            // aliran yang masih harus dibawa batang utama dari titik ini
            bool dropHot = false;
            for (int t = 0; t < 4; t++) {
                float x = s.tanks[t].rect.x + s.tanks[t].rect.z / 2;
                // Air butuh waktu merambat dari chip, jadi titik yang lebih jauh melihat aliran yang lebih lama.
                float f = past(flows, s, t, max(min(p.x, x) - PORT, 0.0) / PIPE_SPEED);
                // Batang utama membawa aliran untuk semua tangki setelah titik ini.
                float carried = f * smoothstep(x + 6, x - 6, p.x);
                if (t < 2) hot = max(hot, carried); else cold = max(cold, carried);
                float from = SUPPLY, to = roof + 7;
                float d = box(p - float2(x, (from + to) / 2), float2(PIPE, (to - from) / 2), 2);
                // Kerah di sambungan tangki.
                float collar = box(p - float2(x, roof - 1), float2(PIPE + 4, 3), 2);
                d = min(d, collar);
                if (d < drop) { drop = d; dropFlow = f; dropX = x; dropHot = t < 2; }
            }
            float d = smin(trunk, drop, 5);
            if (d < 9) {
                float2 side = p - float2(dropX, line);
                float4 v = 0, h = 0;
                if (d < 0 && drop < 0.5) {
                    v = stream(dropHot ? s.hot.rgb : s.liquid.rgb, PIPE, side.x, p.y - line + dropX, -s.travel.x, dropFlow, false, water.place.z);
                    v.a *= smoothstep(0.5, -0.7, drop) * smoothstep(1.0, 5.0, side.y);
                }
                if (d < 0 && trunk < 0.5) {
                    // Dua aliran berdampingan, tidak dicampur: jingga di sisi bawah, biru di sisi atas,
                    // dengan tebal sesuai derasnya dan batas yang bergelombang.
                    float share = hot / max(hot + cold, 0.001);
                    float border = mix(PIPE, waterline(max(hot, cold), PIPE), share) + ripple(p.x, -s.travel.x, water.place.z) * 5 * share * (1 - share);
                    float3 tone = mix(s.liquid.rgb, s.hot.rgb, smoothstep(-1.0, 1.0, side.y - border));
                    h = stream(tone, PIPE, side.y, p.x, -s.travel.x, max(hot, cold), true, water.place.z);
                    h.a *= smoothstep(0.5, -0.7, trunk);
                }
                color = joint(color, s.glass.rgb, s.grid.rgb, PIPE, d, smoothstep(-5.0, 5.0, drop - trunk), side, v, h);
            }
            float2 c = float2(PORT - 14, line), q = p - c;
            float total = max(max(s.inflow.x, s.inflow.y), max(s.inflow.z, s.inflow.w));
            // Chip: sumber beban. Intinya menyala saat ada beban baru, sewarna aliran terbesarnya.
            float3 lit = mix(s.liquid.rgb, s.hot.rgb, smoothstep(0.4, 0.6, hot / max(hot + cold, 0.001)));
            float pins = max(box(q, float2(17, 17), 1), -box(q, float2(12, 12), 1));
            float2 comb = abs(fract(q / 6.0 + 0.5) - 0.5) * 6;
            bool side = abs(q.x) > abs(q.y);
            float tooth = smoothstep(1.4, 0.7, side ? comb.y : comb.x) * step(min(abs(q.x), abs(q.y)), 9.5);
            color = mix(color, mix(s.grid.rgb, lit, total * 0.8), smoothstep(0.5, -0.5, pins) * tooth);
            float shell = box(q, float2(13, 13), 4);
            color = mix(color, s.glass.rgb, smoothstep(0.6, -0.6, shell) * 0.8);
            if (shell < 1.5) color = glassEdge(color, s.grid.rgb, shell, boxNormal(q, float2(13), 4), 5, 0.9);
            float core = box(q, float2(6.5, 6.5), 1.5);
            float pulse = total * (0.8 + 0.2 * sin(time * 7));
            color = mix(color, mix(s.grid.rgb, lit + 0.12, pulse), smoothstep(0.6, -0.6, core));
            color += lit * pulse * 0.35 * exp(-max(core, 0.0) * 0.35) * step(0, core) * step(shell, 0);
        }

        // Pipa pendek dua arah antara swap dan memori, di dekat dasar supaya selalu terendam.
        float4 swap = s.tanks[4].rect;
        float linkLeft = swap.x + swap.z, linkRight = s.tanks[1].rect.x, linkY = base - 16;
        if (p.x > linkLeft - 1 && p.x < linkRight + 1 && abs(p.y - linkY) < 11) {
            float2 q = p - float2((linkLeft + linkRight) / 2, linkY);
            float half_ = (linkRight - linkLeft) / 2;
            float d = min(box(q, float2(half_ + 4, 5), 1), box(float2(abs(q.x) - half_, q.y), float2(4, 9), 2));
            color = mix(color, pipe(color, s.glass.rgb, s.grid.rgb, s.liquid.rgb, PIPE, d, q.y, p.x, -s.link.y, s.link.x, water.place.z), s.tanks[4].info.z > 0.5 ? 0.6 : 1.0);
        }

        for (int t = 0; t < 5; t++) {
            float4 r = s.tanks[t].rect;
            float2 center = p - r.xy - r.zw / 2;
            float d = box(center, r.zw / 2, CORNER);
            if (d > 9) continue;
            float2 n = boxNormal(center, r.zw / 2, CORNER);
            if (d > 1.5) { color = glassShadow(color, d, n); continue; }
            int first = int(s.tanks[t].info.x), count = int(s.tanks[t].info.y);
            float2 q = float2(p.x - r.x, r.y + r.w - p.y);
            float3 body = clearGlass(p, back, d, n, 12, s.glass.rgb, water);
            float quarter = q.y / r.w * 4, line = abs(quarter - round(quarter)) * r.w / 4;
            if (round(quarter) > 0 && round(quarter) < 4) body = mix(body, s.grid.rgb, smoothstep(0.9, 0.3, line) * 0.8);

            float top = count > 0 ? layers[first + count - 1].value.x * r.w : 0;
            float sway = wave(heights + t * COLUMNS, q.x / r.z);
            sway += min(top * 0.1, 0.9) * sin(q.x * 0.05 + time * 1.3 + t * 2.0);
            // Air merayap naik sedikit di dinding kaca.
            sway += min(top * 0.2, 2.6) * exp(-max(min(q.x, r.z - q.x), 0.0) / 3.5);
            // Ruang dibengkokkan mengikuti gelombang; rata-ratanya nol sehingga level tetap akurat.
            float y = q.y - sway * exp(-max(top - q.y, 0.0) / 55);
            float3 crown = count > 0 ? layers[first + count - 1].color.rgb : s.liquid.rgb;

            float landing = s.tanks[t].info.w, middle = q.x - r.z / 2;
            // Pancuran paling lebar 28 titik dari tengah, termasuk lengkungnya.
            if (t < 4 && y > top - 2 && abs(middle) < 28) {
                // Setiap titik kucuran adalah air yang keluar dari pipa T detik lalu. Karena itu ujungnya benar-benar
                // jatuh saat mulai, ekornya ikut turun saat berhenti, dan polanya makin meregang saat makin cepat.
                float fall = max(r.w - q.y, 0.0);
                float v = sqrt(FALL_SPEED * FALL_SPEED + 2 * GRAVITY * fall), T = (v - FALL_SPEED) / GRAVITY;
                float flow = past(flows, s, t, (r.x + r.z / 2 - PORT) / PIPE_SPEED + T);
                if (flow > 0.015) {
                    float born = time - T + t * 7.3;
                    float bend = (noise(float2(born * 2.6, 5)) - 0.5) * 7 * saturate(fall / 170);
                    float x = middle - bend;
                    // Makin cepat makin ramping, lalu melebar sedikit saat menekan permukaan.
                    float neck = 1.2 + 4.8 * sqrt(flow), wide = neck * sqrt(FALL_SPEED / v) * 1.18;
                    wide *= 1 + (noise(float2(born * 13, 11 + (x > 0 ? 3 : 0))) - 0.5) * 0.36;
                    // Plateau-Rayleigh: tegangan permukaan mencekik pancuran setiap 9 kali jari-jarinya. Cekikannya tumbuh
                    // eksponensial dan jauh lebih cepat di pancuran tipis, jadi yang kecil putus menjadi butiran di tengah jalan.
                    float beat = fract(born * BEAD_RATE + 0.5 * noise(float2(born * 2.0, 29)));
                    float choke = 0.04 * exp(min(T * 13 * pow(BEAD_NECK / neck, 1.5), 4.5));
                    wide *= sqrt(max(1 - 1.4 * min(choke, 1.2) * cos(beat * 2 * M_PI_F), 0.0));
                    // Isi satu ruas yang putus membulat menjadi butir berjari-jari 1,89 kali pancurannya.
                    float along = (beat - 0.5) / BEAD_RATE * v / 1.5, bead = 1.89 * neck * 0.8;
                    wide = mix(wide, sqrt(max(bead * bead - along * along, 0.0)), smoothstep(0.8, 1.8, choke));
                    wide += 9 * flow * exp(-max(y - top, 0.0) * 0.30);
                    float body_ = smoothstep(0.8, -0.8, abs(x) - wide) * smoothstep(0.4, 1.0, wide);
                    float side = x / max(wide, 0.6);
                    // Silinder air: terang di kiri, gelap di tepi kanan, dengan urat yang terpilin.
                    float strand = sin(side * 2.4 + born * 21 + 2.5 * noise(float2(born * 6, 40)));
                    float light = 1.02 + 0.10 * strand - 0.16 * smoothstep(0.35, 1.0, side);
                    float shine = 0.42 * smoothstep(0.30, 0.0, abs(side + 0.42)) * smoothstep(1.2, 2.6, wide);
                    // Sewarna pipanya, lalu melebur ke warna air di permukaan.
                    float3 tone = mix(t < 2 ? s.hot.rgb : s.liquid.rgb, crown, smoothstep(26.0, 2.0, y - top));
                    body = mix(body, tone * light + shine, body_);
                }
            }
            if (top > 0.5 && y < top + 1) {
                float h = min(y, top - 0.5);
                int i = first + count - 1;
                for (int k = first; k < first + count; k++) if (h < layers[k].value.x * r.w) { i = k; break; }
                float4 tint = float4(layers[i].color.rgb, layers[i].value.z);
                // Campur setengah piksel dengan lapisan di atasnya supaya tepinya tidak bertangga.
                if (i < first + count - 1) {
                    float4 above = float4(layers[i + 1].color.rgb, layers[i + 1].value.z);
                    tint = mix(tint, above, smoothstep(1.0, 0.0, layers[i].value.x * r.w - h) * 0.5);
                }
                float across = q.x / r.z;
                float3 fluid = tint.rgb * (0.90 + 0.16 * sin(across * M_PI_F));
                // Bias cahaya yang mengalir pelan di dalam air.
                float2 w = float2(q.x, y) * 0.022;
                float drift = noise(w + float2(time * 0.10, -time * 0.16) + 1.6 * noise(w * 1.4 - time * 0.09));
                fluid *= 0.955 + 0.09 * smoothstep(0.15, 0.85, drift);
                // Celah ke lapisan di atas dan di bawah. Di sekitar lapisan yang disorot celahnya dihilangkan,
                // supaya lapisan tipis pun tetap terlihat utuh.
                float edge = 1e3;
                if (i < first + count - 1)
                    edge = abs(y - layers[i].value.x * r.w) + 3 * max(layers[i].value.z, layers[i + 1].value.z);
                if (i > first)
                    edge = min(edge, abs(y - layers[i - 1].value.x * r.w) + 3 * max(layers[i].value.z, layers[i - 1].value.z));
                fluid = mix(fluid, s.surface.rgb, smoothstep(1.7, 0.3, edge) * (1 - saturate(tint.w)));
                // Kilau tipis tepat di bawah permukaan.
                float depth = top - y;
                fluid = mix(fluid, float3(1), smoothstep(2.4, 0.6, depth) * 0.42 + 0.10 * exp(-max(depth, 0.0) * 0.16));
                if (landing > 0.02) {
                    // Semburan air dan udara di bawah titik jatuh, lalu buih yang menyebar di permukaan.
                    float under = max(depth, 0.0), cone = middle / (5 + 7 * landing + under * 0.30);
                    float burst = landing * exp(-cone * cone) * exp(-under / (16 + 34 * landing));
                    // Yang lebih tipis dari ini tidak terlihat.
                    if (burst > 0.001) {
                        float2 eddy = float2(middle * 0.11, under * 0.07 - time * 3.4);
                        float churn = noise(eddy + 1.4 * noise(eddy * 1.7 + 8) + 0.5 * sin(eddy.yx * 2.3));
                        fluid = mix(fluid, float3(1), burst * (0.14 + 0.40 * churn));
                    }
                    float away = abs(middle), spread = 9 + 30 * landing;
                    float foam = saturate(landing * 1.5) * exp(-away * away / (spread * spread)) * smoothstep(3 + 5 * landing, 0.0, under) * 0.62;
                    if (foam > 0.001) {
                        float froth = smoothstep(0.38, 0.72, noise(float2(away * 0.24 - time * 4.2, under * 0.45 + time * 0.8)));
                        fluid = mix(fluid, float3(1), foam * froth);
                    }
                }
                body = mix(body, fluid, smoothstep(-0.7, 0.7, depth));
            }
            // Pantulan panjang di sisi kiri, memudar ke atas dan ke bawah.
            float tall = saturate(q.y / r.w);
            body += 0.10 * smoothstep(6.0, 9.0, q.x) * smoothstep(15.0, 10.0, q.x) * smoothstep(0.03, 0.30, tall) * smoothstep(0.98, 0.72, tall);
            body = glassEdge(body, s.grid.rgb, d, n, 12, 1);
            float solid = s.tanks[t].info.z > 0.5 ? 0.45 : 1.0;
            color = mix(color, body, smoothstep(0.9, -0.3, d) * solid);
        }
        return float4(color, 1);
    }

    vertex Vertex spriteVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                               constant Scene &s [[buffer(0)]], constant Sprite *sprites [[buffer(1)]]) {
        Sprite sprite = sprites[instance];
        float2 corner = float2(id & 1 ? 1 : -1, id & 2 ? 1 : -1) * (sprite.place.z + 1.5);
        float2 offset = corner;
        float speed = length(sprite.motion.xy);
        if (sprite.color.w > 1.5 && speed > 1) {
            // Percikan memanjang searah geraknya, seperti butir air sungguhan.
            float2 way = sprite.motion.xy / speed;
            float stretch = 1 + min(speed / 210, 0.9);
            offset = way * corner.x * stretch + float2(-way.y, way.x) * corner.y / sqrt(stretch);
        }
        if (sprite.color.w < 0.5) {
            // Gelembung pipih tegak lurus arah geraknya, dengan isi yang tetap.
            float2 major = float2(cos(sprite.motion.x), sin(sprite.motion.x));
            float squash = pow(max(sprite.motion.y, 1.0), 1.0 / 3);
            offset = major * corner.x * squash + float2(-major.y, major.x) * corner.y / (squash * squash);
        }
        float2 p = (sprite.place.xy + offset) / s.view.zw;
        Vertex out;
        out.position = float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1);
        out.local = corner;
        out.radius = sprite.place.z;
        out.alpha = sprite.place.w;
        out.color = sprite.color;
        return out;
    }

    fragment float4 spriteFragment(Vertex in [[stage_in]]) {
        float r = length(in.local), d = r - in.radius;
        float cover = smoothstep(0.7, -0.7, d);
        if (in.color.w > 1.5) {                                                            // percikan
            float spark = smoothstep(in.radius * 0.7, 0.0, length(in.local + float2(0.1, 0.3) * in.radius));
            return float4(mix(in.color.rgb, float3(1), 0.12 + 0.45 * spark), 1) * cover * in.alpha;
        }
        float rim = smoothstep(-max(in.radius * 0.55, 1.2), 0.0, d) * cover;
        if (in.color.w > 0.5) return float4(1) * smoothstep(1.2, 0.0, abs(d)) * 0.6 * in.alpha; // pecah
        // Gelembung: tepi terang, sisi bawah menangkap cahaya, satu titik kilau.
        float lower = 0.65 + 0.35 * in.local.y / max(in.radius, 1.0);
        float glint = smoothstep(in.radius * 0.36, 0.0, length(in.local + float2(0.34, 0.38) * in.radius));
        float a = saturate(rim * rim * 0.62 * lower + cover * 0.08 + glint * 0.75) * in.alpha;
        return float4(a);
    }
    """
}
