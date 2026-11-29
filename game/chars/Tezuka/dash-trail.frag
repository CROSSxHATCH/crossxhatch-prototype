#ifdef GL_ES
precision highp float;
precision highp int;
#endif

uniform sampler2D tex;
uniform sampler2D pal;
uniform vec3 mult;
uniform float alpha;
uniform int mask;
uniform bool isRgba;
uniform float iTime;

in vec2 texcoord;
out vec4 FragColor;

vec4 sampleSprite(vec2 uv)
{
    if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
        return vec4(0.0);
    }
    vec4 sprite = texture(tex, uv);
    if (!isRgba) {
        sprite = texture(pal, vec2(sprite.r * 0.9966, 0.5));
    }
    if (mask == -1) {
        sprite.a = 1.0;
    }
    return sprite;
}

float grain(vec2 cell)
{
    return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 position)
{
    vec2 cell = floor(position);
    vec2 fraction = fract(position);
    vec2 blend = fraction * fraction * (3.0 - 2.0 * fraction);
    float top = mix(grain(cell), grain(cell + vec2(1.0, 0.0)), blend.x);
    float bottom = mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0, 1.0)), blend.x);
    return mix(top, bottom, blend.y);
}

float marble(vec2 uv, float phase)
{
    vec2 point = uv * vec2(6.0, 15.0);
    for (int layer = 0; layer < 3; ++layer) {
        vec2 wave = vec2(sin(point.y + phase), cos(point.x - phase));
        point += wave * 0.68;
    }
    return 0.5 + 0.5 * sin(point.y + 0.4 * point.x);
}

void main()
{
    vec2 uv = texcoord;
    vec2 flow = vec2(iTime * 2.0, 0.0);
    float current = noise(uv * vec2(5.0, 10.0) + flow);
    vec2 ribbonUV = vec2(uv.x * 8.0, uv.y * 26.0 + current * 4.0) + flow;
    float ribbon = noise(ribbonUV);
    float bristle = noise(uv * vec2(12.0, 54.0) + flow);
    float sweep = (current - 0.5) * 0.10;
    float reach = mix(0.04, 0.15, ribbon);

    vec4 body = sampleSprite(uv + vec2(sweep, (ribbon - 0.5) * 0.026));
    vec4 shoulder = sampleSprite(uv + vec2(sweep + reach * 0.45, 0.0));
    vec4 tip = sampleSprite(uv + vec2(sweep + reach, (bristle - 0.5) * 0.035));
    float ridge = shoulder.a * smoothstep(0.24, 0.55, ribbon);
    float wisps = tip.a * smoothstep(0.58, 0.81, ribbon) * smoothstep(0.22, 0.64, bristle);
    float coverage = max(body.a, max(ridge * 0.94, wisps * 0.91));
    if (coverage <= 0.0) {
        FragColor = vec4(0.0);
        return;
    }

    vec3 pigment = body.a > 0.0 ? body.rgb : (shoulder.a > 0.0 ? shoulder.rgb : tip.rgb);
    float light = dot(pigment, vec3(0.2126, 0.7152, 0.0722));
    float marble = marble(uv + vec2(current * 0.025, 0.0), iTime * 4.0);
    float sheen = marble * 0.60 + ribbon * 0.25 + light * 0.15;
    vec3 ink = mix(vec3(0.02, 0.66, 0.52), vec3(0.53, 1.0, 0.12), smoothstep(0.34, 0.45, sheen));
    ink = mix(ink, vec3(0.92, 1.0, 0.63), smoothstep(0.64, 0.72, sheen));

    float opacity = coverage * alpha;
    FragColor = vec4(ink * mult * (isRgba ? opacity : 1.0), opacity);
}
