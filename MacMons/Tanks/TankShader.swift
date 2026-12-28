/// Kode Metal untuk tangki, pipa, dan gelembung. Dikompilasi saat app dibuka sehingga Xcode
/// tidak perlu Metal Toolchain tambahan.
enum TankShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    constant int COLUMNS = \(FluidSimulation.columns);
    constant float SUPPLY = \(TankLayout.supply), DRAIN = \(TankLayout.drain), PORT = \(TankLayout.port);

    struct Tank { float4 rect; float4 info; };      // info: indeks lapisan pertama, jumlah lapisan, redup
    struct Scene {
        float4 view;                                // piksel per titik, waktu, lebar, tinggi
        float4 surface, glass, grid, liquid;
        float4 inflow, outflow;                     // per tangki, 0...1
        float4 travel;                              // jarak alir pipa atas, pipa bawah, putaran pusaran
        float4 link;                                // pipa swap: derasnya, jarak alir
        Tank tanks[5];                              // empat utama, lalu swap
    };
    struct Layer { float4 value; float4 color; };   // value.x = batas atas (0...1), value.z = sorotan
    struct Sprite { float4 place; float4 color; };  // x, y, radius, alpha; color.w = jenis
    struct Vertex { float4 position [[position]]; float2 local; float radius; float alpha; float4 color; };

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
    // Interpolasi Catmull-Rom supaya permukaan air tidak terlihat bersegi.
    float wave(constant float *h, float u) {
        float x = saturate(u) * (COLUMNS - 1);
        int i = min(int(x), COLUMNS - 2);
        float f = x - i, a = h[max(i - 1, 0)], b = h[i], c = h[i + 1], d = h[min(i + 2, COLUMNS - 1)];
        return b + 0.5 * f * (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)));
    }

    // Pipa kaca dengan cairan di dalamnya. `along` = posisi searah aliran, `flow` = derasnya.
    float3 pipe(float3 color, constant Scene &s, float d, float across, float along, float flow) {
        color = mix(color, s.glass.rgb, smoothstep(0.6, -0.6, d));
        float body = smoothstep(0.02, 0.30, flow);
        if (body > 0 && d < 0) {
            float lump = noise(float2(along * 0.045, 3)) * 0.65 + noise(float2(along * 0.12, 9)) * 0.35;
            float radius = mix(1.0, 4.0, saturate(flow * 0.75 + (lump - 0.35) * 0.9));
            float fluid = smoothstep(0.7, -0.7, abs(across) - radius);
            float glint = smoothstep(0.55, 0.80, noise(float2(along * 0.09, across * 0.25 + 20)));
            float3 c = s.liquid.rgb * (1.08 - 0.05 * abs(across)) + 0.30 * glint * smoothstep(2.6, 0.0, abs(across + 1.2));
            color = mix(color, c, fluid * body);
        }
        color += 0.055 * smoothstep(1.2, 0.2, abs(across + 3.0)) * step(d, -0.5);
        return mix(color, s.grid.rgb, smoothstep(1.1, 0.2, abs(d)));
    }

    fragment float4 tanks(float4 at [[position]], constant Scene &s [[buffer(0)]],
                          constant Layer *layers [[buffer(1)]], constant float *heights [[buffer(2)]]) {
        float2 p = at.xy / s.view.x;
        float time = s.view.y;
        float3 color = s.surface.rgb;
        float4 r0 = s.tanks[0].rect;
        float roof = r0.y, base = r0.y + r0.w;

        // Garis skala 0, 25, 50, 75, 100% menembus semua tangki supaya tingginya bisa dibandingkan.
        float mark = (base - p.y) / r0.w * 4;
        if (mark > -0.1 && mark < 4.1 && p.x > r0.x - 6) {
            float d = abs(mark - round(mark)) * r0.w / 4;
            color = mix(color, s.grid.rgb, smoothstep(0.9, 0.3, d) * (fmod(round(mark), 2.0) == 0 ? 1.0 : 0.5));
        }

        // Pipa pemasok di atas dan pipa buang di bawah.
        bool upper = p.y < roof + 9, lower = p.y > base - 1;
        if (upper || lower) {
            float line = upper ? SUPPLY : base + DRAIN;
            float last = s.tanks[3].rect.x + s.tanks[3].rect.z / 2;
            float trunk = box(p - float2((PORT + last) / 2, line), float2((last - PORT) / 2 + 5, 5), 5);
            float drop = 1e3, dropFlow = 0, trunkFlow = 0, dx = 0;
            for (int t = 0; t < 4; t++) {
                float x = s.tanks[t].rect.x + s.tanks[t].rect.z / 2;
                float f = upper ? s.inflow[t] : s.outflow[t];
                // Batang utama membawa aliran untuk semua tangki setelah titik ini.
                trunkFlow = max(trunkFlow, f * smoothstep(x + 6, x - 6, p.x));
                float from = upper ? SUPPLY : base - 1, to = upper ? roof + 7 : base + DRAIN;
                float d = box(p - float2(x, (from + to) / 2), float2(5, (to - from) / 2), 2);
                // Kerah di sambungan tangki.
                float collar = box(p - float2(x, upper ? roof - 1 : base + 3), float2(9, 3), 2);
                d = min(d, collar);
                if (d < drop) { drop = d; dropFlow = f; dx = p.x - x; }
            }
            float d = smin(trunk, drop, 5);
            if (d < 1.5) {
                bool vertical = drop < trunk;
                float travel = upper ? s.travel.x : -s.travel.y;
                float along = vertical ? (upper ? p.y : -p.y) * 1.0 - (upper ? s.travel.x : s.travel.y) : p.x - travel;
                color = pipe(color, s, d, vertical ? dx : p.y - line, along, vertical ? dropFlow : trunkFlow);
            }
            float2 c = float2(PORT - 14, line), q = p - c;
            float total = upper ? max(max(s.inflow.x, s.inflow.y), max(s.inflow.z, s.inflow.w))
                                : max(max(s.outflow.x, s.outflow.y), max(s.outflow.z, s.outflow.w));
            if (upper) {
                // Chip: sumber beban. Intinya menyala saat ada beban baru.
                float pins = max(box(q, float2(17, 17), 1), -box(q, float2(12, 12), 1));
                float2 comb = abs(fract(q / 6.0 + 0.5) - 0.5) * 6;
                bool side = abs(q.x) > abs(q.y);
                float tooth = smoothstep(1.4, 0.7, side ? comb.y : comb.x) * step(min(abs(q.x), abs(q.y)), 9.5);
                color = mix(color, mix(s.grid.rgb, s.liquid.rgb, total * 0.8), smoothstep(0.5, -0.5, pins) * tooth);
                float shell = box(q, float2(13, 13), 3);
                color = mix(color, s.glass.rgb, smoothstep(0.6, -0.6, shell));
                color = mix(color, s.grid.rgb, smoothstep(1.2, 0.3, abs(shell)));
                float core = box(q, float2(6.5, 6.5), 1.5);
                float pulse = total * (0.8 + 0.2 * sin(time * 7));
                color = mix(color, mix(s.grid.rgb, s.liquid.rgb + 0.12, pulse), smoothstep(0.6, -0.6, core));
                color += s.liquid.rgb * pulse * 0.35 * exp(-max(core, 0.0) * 0.35) * step(0, core) * step(shell, 0);
            } else {
                // Pusaran pembuangan: lengan spiral berputar masuk hanya saat ada yang dibuang.
                float r = length(q), angle = atan2(q.y, q.x);
                if (r < 19) {
                    color = mix(color, s.glass.rgb, smoothstep(15.6, 14.4, r));
                    float spiral = 0.5 + 0.5 * sin(angle * 3 + 9 * log(max(r, 1.0)) + s.travel.z);
                    float arms = smoothstep(0.35, 0.95, spiral) * smoothstep(14.5, 11.0, r) * smoothstep(2.0, 6.0, r);
                    color = mix(color, mix(s.grid.rgb, s.liquid.rgb + 0.10, smoothstep(0.0, 0.3, total)), arms * (0.55 + 0.45 * total));
                    color = mix(color, s.surface.rgb * 0.45, smoothstep(4.6, 2.6, r));
                    float notch = smoothstep(0.18, 0.30, abs(fract(angle / (2 * M_PI_F) * 12) - 0.5));
                    color = mix(color, mix(s.grid.rgb, s.liquid.rgb, total * 0.8), smoothstep(1.3, 0.5, abs(r - 16.2)) * notch);
                }
            }
        }

        // Pipa pendek dua arah antara swap dan memori, di dekat dasar supaya selalu terendam.
        float4 swap = s.tanks[4].rect;
        float linkLeft = swap.x + swap.z, linkRight = s.tanks[1].rect.x, linkY = base - 16;
        if (p.x > linkLeft - 1 && p.x < linkRight + 1 && abs(p.y - linkY) < 11) {
            float2 q = p - float2((linkLeft + linkRight) / 2, linkY);
            float half_ = (linkRight - linkLeft) / 2;
            float d = min(box(q, float2(half_ + 4, 5), 1), box(float2(abs(q.x) - half_, q.y), float2(4, 9), 2));
            color = mix(color, pipe(color, s, d, q.y, p.x - s.link.y, s.link.x), s.tanks[4].info.z > 0.5 ? 0.6 : 1.0);
        }

        for (int t = 0; t < 5; t++) {
            float4 r = s.tanks[t].rect;
            float d = box(p - r.xy - r.zw / 2, r.zw / 2, 9);
            if (d > 1.5) continue;
            int first = int(s.tanks[t].info.x), count = int(s.tanks[t].info.y);
            float2 q = float2(p.x - r.x, r.y + r.w - p.y);
            float3 body = s.glass.rgb;
            float quarter = q.y / r.w * 4, line = abs(quarter - round(quarter)) * r.w / 4;
            if (round(quarter) > 0 && round(quarter) < 4) body = mix(body, s.grid.rgb, smoothstep(0.9, 0.3, line) * 0.8);

            float top = count > 0 ? layers[first + count - 1].value.x * r.w : 0;
            float sway = wave(heights + t * COLUMNS, q.x / r.z);
            sway += min(top * 0.1, 0.9) * sin(q.x * 0.05 + time * 1.3 + t * 2.0);
            // Ruang dibengkokkan mengikuti gelombang; rata-ratanya nol sehingga level tetap akurat.
            float y = q.y - sway * exp(-max(top - q.y, 0.0) / 55);
            float3 crown = count > 0 ? layers[first + count - 1].color.rgb : s.liquid.rgb;

            // Air jatuh dari pipa: melebar mengikuti derasnya, menyempit saat makin cepat.
            float flow = t < 4 ? s.inflow[t] : 0;
            if (flow > 0.02 && y > top) {
                float fall = r.w - q.y;
                float along = fall * 0.55 - s.travel.x * 1.6;
                float bend = (noise(float2(along * 0.03, 5 + t)) - 0.5) * 3.0 * saturate(fall / 60);
                float wide = 4.4 * sqrt(flow) / (1 + fall * 0.0035);
                wide *= 0.72 + 0.56 * noise(float2(along * 0.07, 11 + t));
                float x = q.x - r.z / 2 - bend;
                float flare = 7 * flow * exp(-(y - top) * 0.28);
                float stream = smoothstep(0.8, -0.8, abs(x) - wide - flare) * smoothstep(0.02, 0.15, flow);
                float shine = smoothstep(1.4, 0.0, abs(x + wide * 0.35)) * 0.30;
                body = mix(body, crown * 1.05 + shine, stream * 0.94);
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
                body = mix(body, fluid, smoothstep(-0.7, 0.7, depth));
            }
            body += 0.05 * smoothstep(4.0, 7.0, q.x) * smoothstep(14.0, 11.0, q.x);
            float solid = s.tanks[t].info.z > 0.5 ? 0.45 : 1.0;
            color = mix(color, body, smoothstep(0.6, -0.6, d) * solid);
            color = mix(color, s.grid.rgb, smoothstep(1.2, 0.2, abs(d)) * 0.9 * solid);
        }
        return float4(color, 1);
    }

    vertex Vertex spriteVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                               constant Scene &s [[buffer(0)]], constant Sprite *sprites [[buffer(1)]]) {
        Sprite sprite = sprites[instance];
        float2 corner = float2(id & 1 ? 1 : -1, id & 2 ? 1 : -1) * (sprite.place.z + 1.5);
        float2 p = (sprite.place.xy + corner) / s.view.zw;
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
        if (in.color.w > 1.5) return float4(in.color.rgb, 1) * cover * in.alpha;          // percikan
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
