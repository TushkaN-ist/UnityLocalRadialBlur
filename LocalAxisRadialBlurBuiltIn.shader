Shader "Custom/LocalAxisRadialBlurBuiltIn"
{
    Properties
    {
        _LocalAxis ("Local Axis", Vector) = (0,1,0,0)
        _Angle ("Angle (degrees)", Range(0, 180)) = 120
        [IntRange] _Samples ("Samples", Range(2, 128)) = 64
        _Sigma ("Gaussian Sigma", Range(0.05, 1.0)) = 0.25
        _DepthThreshold ("Depth Threshold (world units)", Range(0.0, 10.0)) = 1.0
        _Opacity ("Opacity", Range(0.0, 1.0)) = 0.5
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "Queue"="Transparent" }
        GrabPass { "_GrabTexture" }

        Pass
        {
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            Cull Back
            
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float3 _LocalAxis;
            float _Angle;
            int _Samples;
            float _Sigma;
            float _DepthThreshold;
            float _Opacity;

            sampler2D _GrabTexture;
            sampler2D _CameraDepthTexture;

            struct appdata
            {
                float4 vertex : POSITION;
            };

            struct v2f
            {
                float4 pos : SV_POSITION;
                float3 localPos : TEXCOORD0;
                float3 worldPos : TEXCOORD1;
                float4 screenPos : TEXCOORD2;
                float4 grabPos : TEXCOORD3;
            };

            v2f vert (appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.localPos = v.vertex.xyz;
                o.worldPos = mul(unity_ObjectToWorld, float4(v.vertex.xyz, 1.0)).xyz;
                o.screenPos = ComputeScreenPos(o.pos);
                o.grabPos = ComputeGrabScreenPos(o.pos);
                return o;
            }

            float3 rotate_vector(float3 p, float3 axis, float angle)
            {
                float c = cos(angle);
                float s = sin(angle);
                return c * p + s * cross(axis, p) + (1.0 - c) * dot(p, axis) * axis;
            }

            float gaussian(float x, float sigma)
            {
                return exp(-(x * x) / (2.0 * sigma * sigma));
            }

            float4 frag (v2f i) : SV_Target
            {
                float3 localAxis = normalize(_LocalAxis.xyz);
                float4 col = float4(0,0,0,0);
                float weightSum = 0.0;
                float acceptedSamples = 0.0;

                float angleRad = radians(_Angle);
                float step = 1.0 / max(1, _Samples - 1);
                float3 currentWorldPos = i.worldPos;
                
                float currentLinearDepth = LinearEyeDepth(i.pos.z);

                [loop]
                for (int idx = 0; idx < _Samples; idx++)
                {
                    float t = idx * step - 0.5;
                    float angle = t * angleRad * 2.0;
                    float weight = gaussian(t, _Sigma);

                    float3 rotatedLocal = rotate_vector(i.localPos, localAxis, angle);
                    float3 worldPos = mul(unity_ObjectToWorld, float4(rotatedLocal, 1.0)).xyz;
                    float4 clipPos = mul(UNITY_MATRIX_VP, float4(worldPos, 1.0));
                    if (clipPos.w <= 0.0) continue;

                    float4 screenPos = ComputeScreenPos(clipPos);
                    float2 uv = screenPos.xy / screenPos.w;

                    if (uv.x < 0 || uv.x > 1 || uv.y < 0 || uv.y > 1)
                        continue;

                    if (_DepthThreshold > 0.0)
                    {
                        float bgDepthRaw = tex2D(_CameraDepthTexture, uv).r;
                        float bgLinearDepth = LinearEyeDepth(bgDepthRaw);
                        float depthDiff = abs(bgLinearDepth - currentLinearDepth);
                        
                        if (depthDiff > _DepthThreshold)
                            continue;
                        
                        if (bgLinearDepth > _ProjectionParams.z - 1.0)
                            continue;
                    }

                    col += tex2D(_GrabTexture, uv) * weight;
                    weightSum += weight;
                    acceptedSamples += 1.0;
                }

                float4 blurredBackground;
                if (weightSum > 0.0)
                {
                    blurredBackground = col / weightSum;
                    
                    float coverage = acceptedSamples / (float)_Samples;
                    float alpha = coverage * _Opacity;
                    
                    blurredBackground.a = alpha;
                }
                else
                {
                    blurredBackground = float4(0, 0, 0, 0);
                }

                return blurredBackground;
            }
            ENDCG
        }
    }
    FallBack Off
}