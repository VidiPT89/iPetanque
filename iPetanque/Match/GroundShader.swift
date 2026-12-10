import Foundation
import simd

/// The ground and the sky, one pixel at a time: each pixel casts a ray from the camera,
/// meets the ground plane and reads the ground picture there. Above the horizon, the sky.
enum GroundShader {
    static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255, Float(hex & 0xFF) / 255)
    }

    static let source = """
    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    void main() {
        vec2 px = v_tex_coord * u_size;
        vec2 s = px - 0.5 * u_size;
        vec3 dir = normalize(u_fwd * u_focal + u_right * s.x + u_up * s.y);
        if (dir.z < -0.0008) {
            float t = -u_cam.z / dir.z;
            vec3 p = u_cam + dir * t;
            vec2 uv = vec2((p.x - u_area.x) / u_area.z, (p.y - u_area.y) / u_area.w);
            vec3 c = texture2D(u_ground, uv).rgb;
            float near = clamp(1.6 - t * 0.12, 0.0, 1.0);
            float g = hash21(floor(p.xy * 220.0));
            c *= 0.94 + 0.12 * g * near;
            if (u_dapple > 0.0) {
                float a = sin(p.x * 2.3 + u_time * 0.35 + sin(p.y * 1.3)) * sin(p.y * 1.9 - u_time * 0.22 + sin(p.x * 0.9) * 1.5);
                float b = sin(p.x * 5.1 - u_time * 0.5) * sin(p.y * 4.3 + u_time * 0.4);
                float shade = smoothstep(0.05, 0.55, a + 0.25 * b);
                c *= 1.0 - u_dapple * shade;
            }
            if (u_circle.z > 0.5) {
                float dc = length(p.xy - u_circle.xy);
                float w = 0.011 + t * 0.0012;
                float ring = 1.0 - smoothstep(0.0, w, abs(dc - 0.25));
                c = mix(c, vec3(0.97, 0.95, 0.9), ring * 0.9);
                float inside = 1.0 - smoothstep(0.24, 0.25, dc);
                c *= 1.0 - inside * 0.06;
            }
            c *= u_tint;
            float f = clamp((t - 12.0) / 26.0, 0.0, 1.0);
            c = mix(c, u_fog, f * 0.75);
            gl_FragColor = vec4(c, 1.0);
        } else {
            float h = clamp(dir.z * 3.2, 0.0, 1.0);
            vec3 sky = mix(u_skyHorizon, u_skyTop, pow(h, 0.55));
            float sd = max(dot(dir, normalize(u_sun)), 0.0);
            sky += u_sunColor * (pow(sd, 900.0) * 1.4 + pow(sd, 60.0) * 0.35 + pow(sd, 6.0) * 0.12);
            float cloud = sin(dir.x * 9.0 + u_time * 0.01) * sin(dir.z * 26.0 + dir.x * 3.0) * 0.5 + 0.5;
            sky = mix(sky, vec3(1.0), smoothstep(0.82, 1.0, cloud) * 0.18 * h);
            gl_FragColor = vec4(sky, 1.0);
        }
    }
    """
}
