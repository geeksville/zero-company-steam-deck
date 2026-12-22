-- SWZC_DeckOptimizer v1.8
-- Automatic, zero-hitch runtime CPU & GPU scene optimizer for Star Wars: Zero Company on Steam Deck OLED (90 Hz).
-- Full-rate cinematics, Niagara VFX, weapon fire, Galaxy Map, hair/limbs, non-Nanite holograms, indoor spotlight
-- character shadows, denoised SSAO, Medium shading + half-res SSS + Capsule Shadows, 100% Native 800p + lsfg-vk 2x.
-- Runs ONLY on map transitions (never runs heavy FindAllOf sweeps during active gameplay -> ZERO periodic hitches!).

local UEHelpers = require("UEHelpers")

local MOD_NAME = "SWZC_DeckOptimizer"
local optimized_world = ""
local pending_passes = 0
local logged_world_source = false

local function log(msg)
    print(string.format("[%s] %s", MOD_NAME, tostring(msg)))
end

-- O(1) active UWorld lookup. Avoids UEHelpers.GetWorld(), which calls
-- UEHelpers.GetPlayerController() -> FindAllOf("PlayerController") and triggers
-- a full GUObjectArray linear scan (~150 ms GameThread hitch under FEX/Proton
-- when bUseUObjectArrayCache=false) on every 2 s watcher tick.
local function get_world()
    local ok_vp, w_vp = pcall(function()
        local vp = UEHelpers.GetGameViewportClient()
        if vp and vp:IsValid() then
            local w = vp.World
            if w and w:IsValid() then return w end
        end
        return nil
    end)
    if ok_vp and w_vp and w_vp:IsValid() then
        if not logged_world_source then
            logged_world_source = true
            log("world watcher using O(1) Engine.GameViewport.World")
        end
        return w_vp
    end

    local ok_gi, w_gi = pcall(function()
        local gi = UEHelpers.GetGameInstance()
        if gi and gi:IsValid() then
            local w = gi:GetWorld()
            if w and w:IsValid() then return w end
        end
        return nil
    end)
    if ok_gi and w_gi and w_gi:IsValid() then
        if not logged_world_source then
            logged_world_source = true
            log("world watcher using O(1) GameInstance:GetWorld()")
        end
        return w_gi
    end

    -- Startup fallback before Engine/GameInstance are ready
    local ok2, w2 = pcall(function() return FindFirstOf("World") end)
    if ok2 and w2 and w2:IsValid() then return w2 end
    return nil
end

local function exec_cvar(world, cmd)
    pcall(function()
        local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        if ksl and ksl:IsValid() and world and world:IsValid() then
            ksl:ExecuteConsoleCommand(world, cmd, nil)
        end
    end)
end

local function apply_runtime_cvars(world, is_hub)
    local cvars = {
        "r.Nanite 0",
        "r.Nanite.Tessellation 0",
        "r.DynamicGlobalIlluminationMethod 0",
        "r.Lumen.DiffuseIndirect.Allow 0",
        "r.Lumen.TranslucencyVolume.Enable 0",
        "r.ReflectionMethod 0",
        "r.Lumen.Reflections.Allow 0",
        "r.DistanceFieldAO 0",
        "r.SSR.Quality 0",
        "r.SkyLight.RealTimeReflectionCapture 0",
        "r.SkylightIntensityMultiplier 0.72",
        "r.Shadow.Virtual.Enable 0",
        "r.AllowPointLightCubemapShadows 0",
        "r.Shadow.PerObject 0",
        "r.Shadow.CacheWholeSceneShadows 1",
        "r.Shadow.CachedShadowsCastFromMovablePrimitives 1",
        "r.Shadow.CSMCaching 1",
        "r.Shadow.MaxNumPointShadowCacheUpdatesPerFrame 0",
        "r.Shadow.MaxNumSpotShadowCacheUpdatesPerFrame 2",
        "r.Shadow.CSM.MaxCascades 1",
        "r.Shadow.MaxCSMResolution 768",
        "r.Shadow.MaxResolution 256",
        "r.Shadow.DistanceScale 0.5",
        "r.Shadow.RadiusThreshold 0.025",
        "r.CapsuleShadows 1",
        "r.CapsuleShadowsFullResolution 0",
        "r.LightFunctionQuality 1",
        "r.AllowLandscapeShadows 0",
        "r.LightMaxDrawDistanceScale 1.0",
        "r.VolumetricFog 0",
        "r.VolumetricCloud 0",
        "r.Fog 1",
        "r.HairStrands.Enable 0",
        "r.HairStrands.Strands 0",
        "r.Cloth.Enable 0",
        "r.HologramCaptureRenderPass 1",
        "r.HologramCaptureUseMainNanitePass 0",
        "r.HologramCapture.BloomDownsample 2",
        "r.MaterialQualityLevel 2",
        "r.SSS.Scale 1",
        "r.SSS.SampleSet 0",
        "r.SSS.Quality 0",
        "r.SSS.HalfRes 1",
        "r.DetailMode 1",
        "r.SkinCache.Mode 0",
        "r.SkinCache.DefaultBehavior 0",
        "r.SceneColorFormat 3",
        "r.GBufferFormat 1",
        "r.SeparateTranslucency 1",
        "r.SeparateTranslucencyScreenPercentage 100",
        "r.TranslucencyLightingVolumeDim 16",
        "r.AmbientOcclusionLevels 1",
        "r.AmbientOcclusionMaxQuality 65",
        "r.AmbientOcclusion.Denoiser 1",
        "r.AmbientOcclusionRadiusScale 1.2",
        "r.AmbientOcclusionStaticFraction 0",
        "r.BloomQuality 1",
        "r.Bloom.ScreenPercentage 50",
        "r.DepthOfFieldQuality 0",
        "r.MotionBlurQuality 0",
        "r.LensFlareQuality 0",
        "r.SceneColorFringeQuality 0",
        "r.DynamicRes.OperationMode 0",
        -- Leave upscaler selection (FSR / XeSS / DLSS / TSR), AntiAliasingMethod
        -- and ScreenPercentage under user/game control so Vela/OptiScaler FSR4
        -- upscaling works on handhelds like Odin 3.
        "r.FidelityFX.FI.Enabled 0",
        "r.AMD.AntiLag2 0",
        "r.Tonemapper.Sharpen 0.55",
        "r.Tonemapper.Quality 2",
        "r.VRS.Enable 0",
        "r.VRS.ContrastAdaptiveShading 0",
        "Slate.EnableGlobalInvalidation 1",
        "Slate.CopyBackbufferToSlatePostRenderTargets 1",
        "r.EarlyZPass 1",
        "r.EarlyZPassMovable 0",
        "r.HZBOcclusion 0",
        "r.AllowOcclusionQueries 1",
        "r.Decal.FadeScreenSizeMult 2.0",
        "r.Decal.StencilSizeThreshold 0.03",
        "r.MinScreenRadiusForDepthPrepass 0.06",
        "r.MinScreenRadiusForLights 0.03",
        "r.ViewDistanceScale 0.65",
        "r.StaticMeshLODDistanceScale 3.0",
        "r.SkeletalMeshLODBias 0",
        "r.SkeletalMeshLODRadiusScale 0.55",
        "r.LandscapeLODDistributionScale 0.3",
        "foliage.DensityScale 0.2",
        "foliage.MinimumScreenSize 0.06",
        "grass.DensityScale 0.05",
        "r.Streaming.PoolSize 640",
        "r.Streaming.MipBias 0",
        "r.VT.PoolSizeScale 0.3",
        "r.MaxAnisotropy 4",
        "r.VT.MaxAnisotropy 4",
        "a.URO.Enable 1",
        "p.ClothPhysics 0",
        "fx.Niagara.QualityLevel 0",
        "r.EmitterSpawnRateScale 0.35",
        "r.ParticleLightQuality 0",
        "br.graphics.EnableCutdownObjectHiding 1",
        "br.graphics.PerfTelemetryEnabled 0",
        "br.graphics.NaniteTelemetryEnabled 0",
        "br.graphics.VTWatermarkTelemetryEnabled 0",
        -- Bit Reactor background systems: throttle LOS raycasting, idle camera
        -- round-robin, object-hiding sweeps and portrait re-rendering to cut CPU/power.
        "br.BackgroundRayCaster.NumThreads 2",
        "br.BackgroundRayCaster.MSSleepPerChunk 1",
        "br.Camera.SuspendIdleCoordinators 1",
        "br.camera.enableslowtick 1",
        "br.Camera.BackgroundRefreshHz 15",
        "br.ObjectHiding.EventDrivenClean 1",
        "br.npc.Optimizations 1",
        "br.portraits.renderDelta 0.5",
    }
    for _, c in ipairs(cvars) do
        exec_cvar(world, c)
    end
end

local function optimize_scene(world, wname, reason)
    if not world or not world:IsValid() then return end
    if wname == "" or wname:find("PSOLoader", 1, true) then return end

    local is_hub = wname:find("HUB_Root", 1, true) ~= nil
    local is_menu = wname:find("MainMenu", 1, true) ~= nil

    apply_runtime_cvars(world, is_hub)
    if is_menu then return end

    -- 0. One-shot SkyLight recapture on Pass 1 for rich cached ambient sky bounce at 0.0ms ongoing cost
    if reason == "MapLoadPass1" then
        exec_cvar(world, "r.SkylightRecapture")
        for _, sl in ipairs(FindAllOf("SkyLightComponent") or {}) do
            if sl:IsValid() then
                pcall(function() sl:RecaptureSky() end)
            end
        end
    end

    -- 1. Local light draw distance & tiny accent shadow trimming
    --    Preserve character key/rim/hero lights and HUB room fill lights so characters never look flat or dark!
    --    HUB (indoor): trim shadows only on tiny accent lights (<250cm) and leave HUB light draw distances untouched.
    --    Missions (outdoor): trim small accent shadows (<900cm) while preserving sun, key/hero, and primary lights.
    local sh_radius_cutoff = is_hub and 250.0 or 900.0
    local dist_trim, sh_trim = 0, 0
    for _, cls in ipairs({"PointLightComponent", "SpotLightComponent"}) do
        for _, l in ipairs(FindAllOf(cls) or {}) do
            if l:IsValid() then
                pcall(function()
                    local fl = l:GetFullName():lower()
                    local is_char_light = fl:find("char", 1, true) or fl:find("hero", 1, true)
                        or fl:find("key", 1, true) or fl:find("rim", 1, true)
                        or fl:find("hawk", 1, true) or fl:find("holo", 1, true)
                        or fl:find("portrait", 1, true) or fl:find("custom", 1, true)
                    local rad = l.AttenuationRadius or 1000.0
                    if (not is_hub) and (not is_char_light) and l.MaxDrawDistance == 0 then
                        l.MaxDrawDistance = math.max(4000.0, rad * 3.0)
                        l.MaxDistanceFadeRange = 600.0
                        dist_trim = dist_trim + 1
                    end
                    if (not is_char_light) and l.CastShadows and rad < sh_radius_cutoff then
                        l:SetCastShadows(false)
                        sh_trim = sh_trim + 1
                    end
                end)
            end
        end
    end

    -- 2. SkeletalMeshComponents: Enable safe distance-based URO ONLY.
    --    NOTE: Do NOT set VisibilityBasedAnimTickOption=3 or runtime bDisableClothSimulation=true —
    --    forcing VisibilityBasedAnimTickOption=3 causes modular hair/limbs (e.g. Hawks leaning on desk)
    --    to freeze in their previous pose when standing up, and stops off-screen hologram proxy rigs from updating!
    --    Cloth is cleanly disabled at startup via p.ClothPhysics=0 + r.Cloth.Enable=0 so hair stays bound to skeleton bones.
    local sk_n = 0
    for _, s in ipairs(FindAllOf("SkeletalMeshComponent") or {}) do
        if s:IsValid() then
            pcall(function()
                s.bEnableUpdateRateOptimizations = true
                sk_n = sk_n + 1
            end)
        end
    end

    -- 3. Disable editor-only tickable components left active in shipping
    local ed_n = 0
    for _, c in ipairs(FindAllOf("BP_EditorTickable_C_C") or {}) do
        if c:IsValid() then
            pcall(function()
                c:SetComponentTickEnabled(false)
                ed_n = ed_n + 1
            end)
        end
    end

    -- 4. Throttle ONLY non-critical background component ticks
    --    NEVER throttle cameras, SpringArm, CharacterMovement, Niagara VFX, weapon fire, or floating unit flags!
    local comp_rules = {
        AkComponent = 0.06,
        FoleyComponent = 0.06,
        BPC_TauntFXComponent_C = 0.1,
        BPC_ActorBoundsFedSystem_C = 0.1,
        C_StageSnapping_C = 0.2,
        GearKitComponent = 0.1,
        InteractComponent = 0.1,
        OpenableComponent = 0.1,
        C_WorldframeComponent_C = 0.1,
        FootstepComponent = 0.1,
        BP_AmbientCombatComponent_C = 0.2,
        AkSurfaceReflectorSetComponent = 0.25,
        AkLateReverbComponent = 0.25,
        AkRoomComponent = 0.25,
        AkPortalComponent = 0.25,
        BehaviorTreeComponent = 0.08,
    }
    local comp_n = 0
    for cls, iv in pairs(comp_rules) do
        for _, c in ipairs(FindAllOf(cls) or {}) do
            if c:IsValid() then
                pcall(function()
                    c:SetComponentTickInterval(iv)
                    comp_n = comp_n + 1
                end)
            end
        end
    end

    -- 5. Throttle idle / background Actor ticks (leave cinematic cameras, holograms & preview actors unthrottled!)
    local actor_rules = {
        AIC_Planner_C = 0.2,
        BP_Door_HorizontalSliding_HawksOffice_C = 0.1,
        BP_Door_OTR_Narrow_Horizontal_C = 0.1,
        BP_ActorSpawner_C = 0.2,
    }
    local act_n = 0
    for cls, iv in pairs(actor_rules) do
        for _, a in ipairs(FindAllOf(cls) or {}) do
            if a:IsValid() then
                pcall(function()
                    a:SetActorTickInterval(iv)
                    act_n = act_n + 1
                end)
            end
        end
    end

    log(string.format("%s [%s]: lightDist=%d shTrim=%d skel=%d edOff=%d comp=%d act=%d",
        reason, is_hub and "HUB" or "MISSION", dist_trim, sh_trim, sk_n, ed_n, comp_n, act_n))
end

local function check_world_change()
    local world = get_world()
    if not world then return end
    local wname = ""
    pcall(function() wname = world:GetFullName() end)
    if wname == "" or wname:find("PSOLoader", 1, true) then return end

    if wname ~= optimized_world then
        optimized_world = wname
        pending_passes = 2
        -- Settlement passes at +1.5s, +5.0s, and +12.0s to catch streamed sublevels & late mission spawns,
        -- then ZERO sweeps during active gameplay!
        for idx, delay_ms in ipairs({1500, 5000, 12000}) do
            local tag = "MapLoadPass" .. tostring(idx)
            ExecuteWithDelay(delay_ms, function()
                ExecuteInGameThread(function()
                    local w = get_world()
                    if w and w:IsValid() then
                        local cur = ""
                        pcall(function() cur = w:GetFullName() end)
                        if cur == optimized_world then
                            pcall(optimize_scene, w, cur, tag)
                        end
                    end
                end)
            end)
        end
    end
end

-- Lightweight world-change watcher (O(1) pointer check, zero FindAllOf during gameplay!)
LoopAsync(2000, function()
    ExecuteInGameThread(function()
        pcall(check_world_change)
    end)
    return false
end)

log("v1.8 loaded (100% native 800p, full-rate VFX/cinematics/holos, indoor spotlight char shadows, denoised SSAO, Medium shading + HalfRes SSS).")
