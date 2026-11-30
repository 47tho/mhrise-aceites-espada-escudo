-- Aceites de Espada y escudo (de MHGU) para Monster Hunter Rise: Sunbreak
-- Aceites afinidad, destructor, resistencia y precisión, desde una rueda (solo uno activo a la vez).
-- Mando: LB + clic del stick derecho abre la rueda; stick derecho elige; A aplica; B cierra. Teclado: F5.
-- El aceite del caos se activa con la técnica de seda "Aceite destructor" de Rise, mientras dure.
-- Va en: MonsterHunterRise\reframework\autorun\
-- Configuración y diagnóstico: menú de REFramework (tecla Inicio) > Script Generated UI > Aceites (Espada y escudo)
-- Informe de diagnóstico: MonsterHunterRise\reframework\data\aceites_ss_informe.json

local NOMBRE = "Aceites (Espada y escudo)"
local CFG_FILE = "aceites_ss.json"
local INFORME = "aceites_ss_informe.json"

-------------------------------------------------------------------- configuración
local cfg = {
    tecla = 0x74,            -- F5 (código de tecla virtual de Windows)
    pad1 = "LB",             -- LB
    pad2 = "RS",             -- clic del stick derecho
    usos = 5,                -- aceites de cada tipo por misión
    duracion = 60,           -- segundos
    afinidad = 20,           -- +% de afinidad
    destructor = 1.15,       -- multiplicador de tambaleo/rotura
    res_ko = 3,              -- aceite resistencia: KO en cada corte de espada a la cabeza
    res_agotamiento = 2,     -- aceite resistencia: agotamiento añadido por golpe
    res_duracion = 60,       -- aceite resistencia: segundos
    solo_mision = false,     -- true = solo se abre dentro de una misión
    invertir_y = false,      -- si arriba/abajo del stick salen al revés en la rueda
    informe_auto = false,    -- true = guarda el informe de diagnóstico solo tras 8 golpes
    animacion = "nodo",      -- al aplicar: "nodo" (acción completa), "solo" (solo animación) o "ninguna"
}
do
    local ok, d = pcall(json.load_file, CFG_FILE)
    if ok and type(d) == "table" then for k, v in pairs(d) do if cfg[k] ~= nil then cfg[k] = v end end end
end
local function guardar() pcall(json.dump_file, CFG_FILE, cfg) end

-------------------------------------------------------------------- utilidades
local diag = {}        -- estado de cada pieza: true / texto de error
local muestras = {}    -- primeros golpes, para el informe
local function td(n) local ok, t = pcall(sdk.find_type_definition, n) return ok and t or nil end

local function campos(t)   -- campos propios y heredados
    local out = {}
    while t do
        local ok, fs = pcall(t.get_fields, t)
        if ok and fs then for _, f in ipairs(fs) do table.insert(out, f) end end
        t = t:get_parent_type()
    end
    return out
end

local function metodos(t, patron)
    local out = {}
    while t do
        local ok, ms = pcall(t.get_methods, t)
        if ok and ms then
            for _, m in ipairs(ms) do
                local n = m:get_name()
                if not patron or n:lower():find(patron) then
                    local p = {}
                    local okp, pt = pcall(m.get_param_types, m)
                    if okp and pt then for _, x in ipairs(pt) do table.insert(p, x:get_full_name()) end end
                    local okr, rt = pcall(m.get_return_type, m)
                    table.insert(out, t:get_full_name() .. "::" .. n .. "(" .. table.concat(p, ", ") .. ") -> " .. (okr and rt and rt:get_full_name() or "?"))
                end
            end
        end
        t = t:get_parent_type()
    end
    return out
end

local function enum_vals(t)
    local out = {}
    if not t then return out end
    local ok, fs = pcall(t.get_fields, t)
    if not ok or not fs then return out end
    for _, f in ipairs(fs) do
        if f:is_static() then
            local okv, v = pcall(f.get_data, f, nil)
            if okv and type(v) == "number" then out[f:get_name()] = v end
        end
    end
    return out
end

-------------------------------------------------------------------- juego
local function singleton(n) local ok, s = pcall(sdk.get_managed_singleton, n) return ok and s or nil end

local function jugador()
    local pm = singleton("snow.player.PlayerManager")
    if not pm then return nil end
    local ok, p = pcall(pm.call, pm, "findMasterPlayer")
    return ok and p or nil
end

local function estado_juego()
    local gm = singleton("snow.SnowGameManager")
    if not gm then return -1 end
    local ok, s = pcall(gm.call, gm, "getStatus")
    return ok and s or -1
end

local function con_espada(p)
    if not p then return false end
    local ok, n = pcall(function() return p:get_type_definition():get_full_name() end)
    return ok and n == "snow.player.ShortSword"
end

-------------------------------------------------------------------- estado de los aceites
local ACEITES = {
    { id = "afinidad",    nombre = "Aceite afinidad",    desc = "+afinidad" },
    { id = "destructor",  nombre = "Aceite destructor",  desc = "tambaleo y roturas x1.2" },
    { id = "resistencia", nombre = "Aceite resistencia", desc = "agotamiento y KO" },
    { id = "precision",   nombre = "Aceite precisión",   desc = "Ojo mental: sin rebotes" },
    -- el del caos no está en el menú: lo activa la técnica de seda "Aceite destructor" de Rise
    { id = "caos",        nombre = "Aceite del caos",    desc = "todos los efectos" },
}
local MENU = { ACEITES[1], ACEITES[2], ACEITES[3], ACEITES[4] }
local usos, fin = {}, {}      -- usos restantes / instante en que acaba cada aceite
local function reiniciar()
    for _, a in ipairs(ACEITES) do usos[a.id] = (a.id == "caos") and 0 or cfg.usos; fin[a.id] = 0 end
end
reiniciar()

local function activo(id) return os.clock() < (fin[id] or 0) end
local function caos() return activo("caos") end
-- fuerza de un efecto: 0 apagado, 1 normal, 2 doble (aceite normal encima del aceite del caos)
local function fuerza(id)
    local n, c = activo(id), caos()
    if n and c then return 2 end
    if n or c then return 1 end
    return 0
end

-- la técnica de seda Aceite destructor de Rise activa el aceite del caos mientras dura
local caos_segundos, prueba_caos = nil, false
local function actualizar_caos(p)
    local okb, on = pcall(p.call, p, "get_IsOilBuff")
    if prueba_caos or (okb and on) then
        fin.caos = os.clock() + 0.3
        local okt, t = pcall(p.call, p, "get_OilBuffTimer")
        caos_segundos = (okt and type(t) == "number" and not prueba_caos) and t or nil
        if caos_segundos and caos_segundos > 600 then caos_segundos = caos_segundos / 60 end   -- si viene en fotogramas
        diag.caos = okb and true or "no existe get_IsOilBuff"
    elseif not okb then
        diag.caos = "no existe get_IsOilBuff"
    end
end

-------------------------------------------------------------------- animación al aplicar un aceite
-- Se lanza la acción de la técnica de seda Aceite destructor (nodo del árbol de comportamiento
-- "atk.Atk_wire A_Oil_MR.main", visto en el registro), pero sin activar el aceite del juego,
-- así que no cuenta como aceite del caos.
local NODO_ACEITE = 2162233129
local NODO_ACEITE_NOMBRE = "atk.Atk_wire A_Oil_MR.main"
local anim = { lanzado = -100, resultado = "sin usar" }

local function arbol(p)
    local ok, bt = pcall(function()
        return p:call("get_GameObject"):call("getComponent(System.Type)", sdk.typeof("via.behaviortree.BehaviorTree"))
    end)
    return ok and bt or nil
end

local function animar_aceite()
    if cfg.animacion == "ninguna" then return end
    local p = jugador()
    local bt = p and arbol(p)
    if not bt then anim.resultado = "no encontré el árbol de comportamiento"; return end
    local okn, nombre = pcall(bt.call, bt, "getCurrentNodeName", 0)
    nombre = okn and tostring(nombre) or ""
    if not nombre:find("^atk%.") then anim.resultado = "arma enfundada: sin animación"; return end
    anim.lanzado = os.clock()
    if cfg.animacion == "nodo" then
        local info = nil
        pcall(function() info = ValueType.new(sdk.find_type_definition("via.behaviortree.SetNodeInfo")) end)
        local ok1 = pcall(bt.call, bt, "setCurrentNode(System.UInt64, System.UInt32, via.behaviortree.SetNodeInfo)", NODO_ACEITE, 0, info)
        if ok1 then anim.resultado = "acción lanzada (nodo)"; return end
        local ok2 = pcall(bt.call, bt, "setCurrentNode(System.String, System.UInt32, via.behaviortree.SetNodeInfo)", NODO_ACEITE_NOMBRE, 0, info)
        if ok2 then anim.resultado = "acción lanzada (nombre)"; return end
    end
    -- solo la animación (o si falla lo anterior)
    local ok3 = pcall(function()
        local layer = p:call("get_GameObject"):call("getComponent(System.Type)", sdk.typeof("via.motion.Motion")):call("getLayer", 0)
        layer:call("changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)", 100, 183, 0.0, 8.0, 2, 0)
    end)
    anim.resultado = ok3 and "solo animación" or "no se pudo animar"
end

-- mientras dura la animación lanzada por el mod, el juego no activa su aceite (ni el del caos)
do
    local SSt = td("snow.player.ShortSword")
    local m = SSt and SSt:get_method("setOilBuff")
    if m then
        sdk.hook(m, function(args)
            if os.clock() - anim.lanzado < 4 then return sdk.PreHookResult.SKIP_ORIGINAL end
        end, function(r) return r end)
    end
end

local function duracion_de(id) return id == "resistencia" and cfg.res_duracion or cfg.duracion end

local function usar(id)
    if (usos[id] or 0) <= 0 then return "No te quedan" end
    usos[id] = usos[id] - 1
    for _, a in ipairs(MENU) do fin[a.id] = 0 end   -- solo un aceite normal a la vez: el nuevo sustituye al anterior
    fin[id] = os.clock() + duracion_de(id)
    return nil
end

-------------------------------------------------------------------- efecto: afinidad
-- Cambiar _CriticalRate no daba críticos (0 de 79 golpes con el aceite), así que el aceite
-- hace su propia tirada en cada golpe que no fue crítico: con probabilidad afinidad/100 lo
-- convierte en crítico (daño físico x1.25, como el crítico base de Rise).
local afi = { base = nil }
local function leer_afinidad(p)       -- solo lectura, para el informe
    local ok, pd = pcall(p.call, p, "get_PlayerData")
    if ok and pd then local okc, cur = pcall(pd.get_field, pd, "_CriticalRate"); if okc then afi.base = cur end end
end
local CRIT_MULT = 1.25

-------------------------------------------------------------------- efecto: daño (destructor, resistencia, carga del caos)
local INFO_T = td("snow.hit.EnemyCalcDamageInfo.AfterCalcInfo_DamageSide")
local function bf(n) return "<" .. n .. ">k__BackingField" end
local function existe(n) return INFO_T and INFO_T:get_field(n) ~= nil end
-- daño a partes (tambaleo y roturas), físico y elemental
local campos_rotura = {}
for _, a in ipairs({ "Physical", "Element" }) do
    for _, b in ipairs({ "PartsVitalDamage", "PartsBreakVitalDamage", "PartsLossVitalDamage", "MultiPartsVitalDamage" }) do
        if existe(bf(a .. b)) then table.insert(campos_rotura, bf(a .. b)) end
    end
end
local campo_stun = existe(bf("StunDamage")) and bf("StunDamage") or nil
local campo_agot = existe(bf("StaminaDamage")) and bf("StaminaDamage") or nil
local campo_crit = existe(bf("CriticalResult")) and bf("CriticalResult") or nil
local campo_cabeza = existe(bf("IsHitStunMeatDamage")) and bf("IsHitStunMeatDamage") or nil   -- golpe en zona de KO (cabeza)
local campos_dano = {}
for _, n in ipairs({ "PhysicalDamage", "ElementDamage" }) do if existe(bf(n)) then table.insert(campos_dano, bf(n)) end end
local stats = { golpes = 0, crit = 0, golpes_aceite = 0, crit_aceite = 0 }
-- campos de "cómo se ve" el golpe; se aprenden de un golpe de escudo a la cabeza
local CAMPOS_MARCA = {}
for _, n in ipairs({ "BaseHitMarkType", "ForceHitUiType", "IsForceCallHitUI" }) do
    if existe(bf(n)) then table.insert(CAMPOS_MARCA, bf(n)) end
end
local marca_ko = {}
local prueba_dano = false
local total_golpes = 0

local function id_jugador(p)
    local pm = singleton("snow.player.PlayerManager")
    for _, m in ipairs({ "getMasterPlayerID" }) do
        local ok, v = pcall(pm.call, pm, m)
        if ok and type(v) == "number" then return v end
    end
    local ok, v = pcall(p.get_field, p, "_PlayerIndex")
    return ok and v or nil
end

local function en_golpe(info)
    if not info then return end
    local p = jugador()
    if not con_espada(p) then return end
    local okt, tipo = pcall(info.call, info, "get_DamageAttackerType")
    if not okt or tipo ~= 0 then return end                    -- 0 = arma del jugador
    local mio = id_jugador(p)
    local oka, atk = pcall(info.call, info, "get_AttackerID")
    if mio and oka and atk ~= mio then return end
    local okm, mar = pcall(info.call, info, "get_IsMarionetteAttack")
    if okm and mar then return end

    local muestra = { aceites = {} }      -- se guarda al final, ya con los efectos aplicados
    for _, a in ipairs(ACEITES) do if activo(a.id) then table.insert(muestra.aceites, a.id) end end


    local fd = fuerza("destructor")
    if fd > 0 then
        local mult = 1 + (cfg.destructor - 1) * fd
        for _, n in ipairs(campos_rotura) do
            local ok, v = pcall(info.get_field, info, n)
            if ok and type(v) == "number" then info:set_field(n, v * mult) end
        end
        diag.destructor = (#campos_rotura > 0) or "no encontré campos de tambaleo/rotura"
    end

    -- aprende cómo marca el juego un golpe con KO a la cabeza (escudo): esos valores se copian
    -- a los cortes con el aceite resistencia para que salga el efecto de aturdimiento
    if campo_stun and campo_cabeza then
        local okh, cabeza = pcall(info.get_field, info, campo_cabeza)
        local oks, st = pcall(info.get_field, info, campo_stun)
        if okh and cabeza and oks and type(st) == "number" and st > 0 then
            for _, campo in ipairs(CAMPOS_MARCA) do
                local ok, v = pcall(info.get_field, info, campo)
                if ok and v ~= nil then marca_ko[campo] = v end
            end
            muestra.golpe_ko_juego = true
        end
    end

    -- aceite resistencia: agotamiento en todos los golpes y KO en los cortes de espada a la cabeza
    -- (el escudo ya hace KO por su cuenta, así que a sus golpes no se les suma)
    local fr = fuerza("resistencia")
    if fr > 0 then
        if campo_agot then
            local ok, v = pcall(info.get_field, info, campo_agot)
            if ok and type(v) == "number" then info:set_field(campo_agot, v + cfg.res_agotamiento * fr) end
        end
        if campo_stun and campo_cabeza then
            local okh, cabeza = pcall(info.get_field, info, campo_cabeza)
            local oks, st = pcall(info.get_field, info, campo_stun)
            if okh and cabeza and oks and type(st) == "number" and st <= 0 then
                info:set_field(campo_stun, cfg.res_ko * fr)
                -- efecto visual de KO: se copia la marca de golpe de un golpe de escudo a la cabeza
                for campo, v in pairs(marca_ko) do pcall(info.set_field, info, campo, v) end
                muestra.ko_resistencia = true
                muestra.marca_copiada = next(marca_ko) ~= nil
            end
        end
        diag.resistencia = (campo_stun and campo_agot and campo_cabeza) and true
            or ("KO: " .. (campo_stun and campo_cabeza and "sí" or "no") .. ", agotamiento: " .. (campo_agot and "sí" or "no"))
    end

    -- aceite afinidad: tirada propia de crítico
    local okc, cr = false, nil
    if campo_crit then okc, cr = pcall(info.get_field, info, campo_crit) end
    local critico_juego = okc and cr == 1
    local fa = fuerza("afinidad")
    local critico_aceite = false
    if fa > 0 and not critico_juego and math.random() < math.min(1, cfg.afinidad * fa / 100) then
        critico_aceite = true
        local fis = { bf("PhysicalDamage"), bf("PhysicalPartsVitalDamage"), bf("PhysicalPartsBreakVitalDamage"),
                      bf("PhysicalPartsLossVitalDamage"), bf("PhysicalMultiPartsVitalDamage") }
        for _, n in ipairs(fis) do
            local ok, v = pcall(info.get_field, info, n)
            if ok and type(v) == "number" then info:set_field(n, v * CRIT_MULT) end
        end
        if campo_crit then pcall(info.set_field, info, campo_crit, 1) end   -- para que el juego lo marque como crítico
        diag.afinidad = true
    end
    stats.golpes = stats.golpes + 1
    if critico_juego then stats.crit = stats.crit + 1 end
    if fa > 0 then
        stats.golpes_aceite = stats.golpes_aceite + 1
        if critico_juego or critico_aceite then stats.crit_aceite = stats.crit_aceite + 1 end
    end
    muestra.critico_aceite = critico_aceite
    muestra.afinidad_juego = afi.base

    -- prueba: duplicar el daño para ver si los cambios llegan al juego
    if prueba_dano then
        for _, n in ipairs(campos_dano) do
            local ok, v = pcall(info.get_field, info, n)
            if ok and type(v) == "number" then info:set_field(n, v * 2) end
        end
    end

    -- últimos 8 golpes, con los aceites que estaban activos
    for _, n in ipairs({ campo_crit, campo_stun, campo_agot, campo_cabeza, bf("BaseHitMarkType"), bf("ForceHitUiType"), bf("IsForceCallHitUI"), bf("HitSoundAttr"), bf("PhysicalDamage"), bf("ElementDamage"), campos_rotura[1] }) do
        if n then local ok, v = pcall(info.get_field, info, n); if ok then muestra[n:gsub("[<>]", ""):gsub("k__BackingField", "")] = v end end
    end
    muestra.prueba_dano = prueba_dano
    table.insert(muestras, muestra)
    if #muestras > 8 then table.remove(muestras, 1) end
    total_golpes = total_golpes + 1
end

local m_golpe = td("snow.enemy.EnemyCharacterBase") and td("snow.enemy.EnemyCharacterBase"):get_method("afterCalcDamage_DamageSide")
if m_golpe then
    sdk.hook(m_golpe, function(args)
        local ok, e = pcall(en_golpe, sdk.to_managed_object(args[3]))
        if not ok then diag.golpe = tostring(e) end
    end, function(r) return r end)
    diag.golpe = true
else
    diag.golpe = "no existe afterCalcDamage_DamageSide"
end

-------------------------------------------------------------------- efecto: precisión (Ojo mental)
local id_ojo, nombre_ojo = nil, nil
local function buscar_ojo()
    local t = td("snow.data.DataShortcut")
    local m = t and t:get_method("getName(snow.data.DataDef.PlEquipSkillId)")
    if not m then return false end
    for i = 1, 300 do
        local ok, n = pcall(m.call, m, nil, i)
        if ok and type(n) == "string" and n ~= "" then
            local l = n:lower()
            if l:find("ojo mental") or l:find("mind's eye") or l:find("mind’s eye") or n:find("心眼") then
                id_ojo, nombre_ojo = i, n; return true
            end
        end
    end
    return true
end

local SKL = td("snow.player.PlayerSkillList")
local m_has = SKL and SKL:get_method("hasSkill")
local pendiente = nil
local consultas = { hasSkill = {}, getSkillData = {} }   -- qué habilidades consulta el juego (diagnóstico)
local function contar(t, id) local k = tostring(id); t[k] = (t[k] or 0) + 1 end
local m_gsd = SKL and SKL:get_method("getSkillData")
if m_gsd then
    sdk.hook(m_gsd, function(args)
        local okid, id = pcall(function() return sdk.to_int64(args[3]) & 0xFFFFFFFF end)
        if okid then contar(consultas.getSkillData, id) end
    end, function(r) return r end)
end
if m_has then
    sdk.hook(m_has, function(args)
        pendiente = sdk.to_int64(args[3]) & 0xFFFFFFFF
        contar(consultas.hasSkill, pendiente)
    end, function(r)
        if id_ojo and pendiente == id_ojo and fuerza("precision") > 0 then
            diag.precision = true
            return sdk.to_ptr(1)
        end
        return r
    end)
end

-- El juego decide los rebotes con PlayerBase.isMindsEyeSkill() (lo vio el informe 2):
-- mientras el aceite precisión (o el del caos) esté activo, devuelve "sí" para tu cazador.
local m_ojo = td("snow.player.PlayerBase") and td("snow.player.PlayerBase"):get_method("isMindsEyeSkill")
local ojo_this = nil
if m_ojo then
    sdk.hook(m_ojo, function(args)
        ojo_this = sdk.to_managed_object(args[2])
    end, function(r)
        if fuerza("precision") > 0 then
            local p = jugador()
            if p and ojo_this and p:get_address() == ojo_this:get_address() then
                diag.precision = true
                return sdk.to_ptr(1)
            end
        end
        return r
    end)
else
    diag.precision = "no existe isMindsEyeSkill"
end

-------------------------------------------------------------------- entrada (teclado y mando)
local BOTONES = enum_vals(td("snow.Pad.Button"))
local NOMBRES_BOTON = {}
for k in pairs(BOTONES) do      -- sin las máscaras (AllMask, LButtonMask...) ni NONE
    if not k:find("Mask") and k ~= "NONE" then table.insert(NOMBRES_BOTON, k) else BOTONES[k] = nil end
end
table.sort(NOMBRES_BOTON)

local function pad_bits()
    local pad = singleton("snow.Pad")
    if not pad then return 0, 0 end
    local ok, hard = pcall(pad.get_field, pad, "hard")
    if not ok or not hard then return 0, 0 end
    local ok1, on = pcall(hard.get_field, hard, "_on")
    local ok2, tr = pcall(hard.get_field, hard, "_trg")
    return (ok1 and on or 0), (ok2 and tr or 0)
end
local function bit(n) return BOTONES[n] or 0 end

-- stick derecho (cámara): con él se elige el aceite en la rueda
local campos_mando, campo_stick_r = {}, nil
do
    local fh = td("snow.Pad") and td("snow.Pad"):get_field("hard")
    local ht = fh and fh:get_type()
    for _, f in ipairs(campos(ht)) do
        local n, ty = f:get_name(), f:get_type():get_full_name()
        table.insert(campos_mando, n .. " : " .. ty)
        local l = n:lower()
        if not campo_stick_r and ty == "via.vec2" and (l:find("axisr") or l:find("analogr") or l:find("stickr")
            or l:find("rstick") or l:find("right")) then
            campo_stick_r = n
        end
    end
    if not campo_stick_r then          -- segundo intento: el segundo via.vec2 suele ser el stick derecho
        local vec = {}
        for _, f in ipairs(campos(ht)) do if f:get_type():get_full_name() == "via.vec2" then table.insert(vec, f:get_name()) end end
        if #vec == 2 then campo_stick_r = vec[2] end
    end
end

local stick = { x = 0, y = 0, fuente = "ninguna" }
local function leer_stick_hid()
    local ok, v = pcall(function()
        local gpt = sdk.find_type_definition("via.hid.GamePad")
        local gp = sdk.get_native_singleton("via.hid.GamePad")
        local dev = sdk.call_native_func(gp, gpt, "getMergedDevice", 0)
        return dev:call("get_AxisR")
    end)
    if ok and v and v.x then stick.x, stick.y, stick.fuente = v.x, v.y, "via.hid" return true end
    return false
end
local function leer_stick_pad(hard)
    if not (campo_stick_r and hard) then return false end
    local ok, v = pcall(hard.get_field, hard, campo_stick_r)
    if ok and v and v.x then stick.x, stick.y, stick.fuente = v.x, v.y, "snow.Pad." .. campo_stick_r return true end
    return false
end

-- mientras la rueda está abierta, el stick derecho no mueve la cámara (si el juego lo permite)
local menu_abierto_ref = { v = false }
local stick_leido_en_hook = false
do
    local fh = td("snow.Pad") and td("snow.Pad"):get_field("hard")
    local ht = fh and fh:get_type()
    local mu = ht and ht:get_method("update")
    if mu and campo_stick_r then
        local this_pad = nil
        sdk.hook(mu, function(args) this_pad = sdk.to_managed_object(args[2]) end, function(r)
            if this_pad then
                stick_leido_en_hook = leer_stick_pad(this_pad)
                if menu_abierto_ref.v then
                    pcall(this_pad.set_field, this_pad, campo_stick_r, Vector2f.new(0, 0))
                    diag.camara = "bloqueada con la rueda abierta"
                end
            end
            return r
        end)
    else
        diag.camara = "no encontré el stick en snow.Pad; la cámara se moverá"
    end
end

local function stick_derecho()
    if not stick_leido_en_hook then
        local pad = singleton("snow.Pad")
        local okh, hard = false, nil
        if pad then okh, hard = pcall(pad.get_field, pad, "hard") end
        if not (okh and leer_stick_pad(hard)) then leer_stick_hid() end
    end
    return stick.x, stick.y
end

if #NOMBRES_BOTON > 0 then        -- nombres de una versión anterior del script
    if not BOTONES[cfg.pad1] then cfg.pad1 = "LB" end
    if not BOTONES[cfg.pad2] then cfg.pad2 = "RS" end
end

local prev_teclas = {}
local function tecla_pulsada(vk)
    local d = reframework:is_key_down(vk)
    local p = prev_teclas[vk]; prev_teclas[vk] = d
    return d and not p
end

-------------------------------------------------------------------- interfaz: rueda de aceites + indicador
-- Rueda radial al estilo de Rise. Mando: LB + clic del stick derecho la abre o la cierra;
-- el stick derecho elige (arriba afinidad, derecha destructor, abajo resistencia, izquierda precisión);
-- A aplica, B cierra. Teclado: F5, flechas, Enter, Retroceso.
local font, font_s = nil, nil
pcall(function()
    font = imgui.load_font("NotoSansJP-Regular.otf", 22, { 0x0020, 0x00FF, 0 })
    font_s = imgui.load_font("NotoSansJP-Regular.otf", 17, { 0x0020, 0x00FF, 0 })
end)

local menu = { abierto = false, sel = 1, msg = nil, msg_t = 0, t_abre = 0 }
local estado_prev = -1
local function aviso(t) menu.msg = t; menu.msg_t = os.clock() + 2.5 end

-- colores (REFramework usa 0xAABBGGRR)
local function rgb(r, g, b, a) return ((a or 255) << 24) | (b << 16) | (g << 8) | r end
local C = {
    fondo = rgb(12, 16, 24, 215), fondo2 = rgb(22, 28, 40, 235), sel = rgb(58, 46, 18, 235),
    oro = rgb(201, 168, 90), oro_claro = rgb(240, 212, 138), sep = rgb(60, 66, 82, 255),
    texto = rgb(232, 220, 192), texto2 = rgb(185, 173, 146), apagado = rgb(110, 110, 110),
    caos = rgb(150, 110, 230),
}
local COLOR_ACEITE = {
    afinidad = rgb(226, 75, 74), destructor = rgb(239, 159, 39),
    resistencia = rgb(99, 165, 40), precision = rgb(55, 138, 221), caos = rgb(150, 110, 230),
}
local EFECTO = {
    afinidad = function(f) return "+" .. cfg.afinidad * f .. "% afinidad" end,
    destructor = function(f) return "Tambaleo y roturas x" .. string.format("%.2f", 1 + (cfg.destructor - 1) * f) end,
    resistencia = function(f) return "Agotamiento y KO en la cabeza x" .. f end,
    precision = function() return "Sin rebotes (Ojo mental)" end,
}
-- posición de cada aceite en la rueda: ángulo en grados (0 = derecha, sentido horario en pantalla)
local DIR = { afinidad = -90, destructor = 0, resistencia = 90, precision = 180 }

local function pantalla()
    local ok, s = pcall(imgui.get_display_size)
    if ok and s and s.x and s.x > 0 then return s.x, s.y end
    return 1920, 1080
end

local function texto(t, x, y, col, centrar, f)
    local pushed = f and pcall(imgui.push_font, f)
    local w = 0
    if centrar then
        local ok, s = pcall(imgui.calc_text_size, t)
        w = (ok and s and s.x) or (#t * 9)
    end
    pcall(draw.text, t, x - w / 2, y, col)
    if pushed then imgui.pop_font() end           -- siempre se equilibra la pila de fuentes
end

-- frasco de aceite dibujado con formas (no hay texturas en esta versión de REFramework)
local function frasco(x, y, s, col)
    draw.filled_rect(x - 3 * s, y - 13 * s, 6 * s, 6 * s, C.texto2)        -- tapón
    draw.filled_rect(x - 2.5 * s, y - 8 * s, 5 * s, 5 * s, col)           -- cuello
    draw.filled_circle(x, y + 3 * s, 8 * s, col, 24)                      -- cuerpo
    draw.filled_circle(x - 3 * s, y + 1 * s, 2 * s, rgb(255, 255, 255, 110), 12)   -- brillo
end

-- arco grueso (para el tiempo restante): puntos pegados a lo largo del círculo
local function arco(x, y, r, frac, col, grosor)
    local n = math.max(2, math.floor(48 * frac))
    for i = 0, n do
        local a = math.rad(-90 + 360 * frac * i / n)
        draw.filled_circle(x + math.cos(a) * r, y + math.sin(a) * r, grosor, col, 8)
    end
end

-- sector de corona circular entre los ángulos a0 y a1 (grados), con cuadriláteros
local function sector(x, y, r0, r1, a0, a1, col)
    local pasos = 12
    for i = 0, pasos - 1 do
        local t0 = math.rad(a0 + (a1 - a0) * i / pasos)
        local t1 = math.rad(a0 + (a1 - a0) * (i + 1) / pasos)
        draw.filled_quad(x + math.cos(t0) * r0, y + math.sin(t0) * r0,
                         x + math.cos(t0) * r1, y + math.sin(t0) * r1,
                         x + math.cos(t1) * r1, y + math.sin(t1) * r1,
                         x + math.cos(t1) * r0, y + math.sin(t1) * r0, col)
    end
end

local function abrir_o_cerrar()
    if menu.abierto then menu.abierto = false return end
    local p = jugador()
    if not con_espada(p) then aviso("Los aceites solo funcionan con Espada y escudo")
    elseif cfg.solo_mision and estado_juego() ~= 2 then aviso("Solo dentro de una misión")
    else menu.abierto = true; menu.t_abre = os.clock() end
end

local function aplicar(i)
    local a = MENU[i]
    local r = usar(a.id)
    aviso(r or (a.nombre .. " aplicado"))
    if not r then menu.abierto = false; pcall(animar_aceite) end
end

local function manejar_menu()
    local on, tr = pad_bits()
    local b1, b2 = bit(cfg.pad1), bit(cfg.pad2)
    local combo = (b1 ~= 0 and b2 ~= 0 and (on & b1) ~= 0 and (tr & b2) ~= 0)
    if tecla_pulsada(cfg.tecla) or combo then abrir_o_cerrar() return end
    if not menu.abierto then return end
    -- el stick derecho apunta al aceite de esa dirección (las flechas en teclado)
    local sx, sy = stick_derecho()
    if sx and sx * sx + sy * sy > 0.35 then
        local y_pantalla = cfg.invertir_y and sy or -sy        -- en pantalla, abajo es positivo
        local ang = math.deg(math.atan(y_pantalla, sx))         -- -90 arriba, 0 derecha, 90 abajo, 180 izquierda
        local idx = math.floor(((ang + 90 + 45) % 360) / 90)    -- 0 arriba, 1 derecha, 2 abajo, 3 izquierda
        menu.sel = idx + 1
    end
    if tecla_pulsada(0x26) then menu.sel = 1 end
    if tecla_pulsada(0x27) then menu.sel = 2 end
    if tecla_pulsada(0x28) then menu.sel = 3 end
    if tecla_pulsada(0x25) then menu.sel = 4 end
    if tecla_pulsada(0x0D) or (tr & bit("RD")) ~= 0 then aplicar(menu.sel) end
    if tecla_pulsada(0x08) or (tr & bit("RR")) ~= 0 then menu.abierto = false end
end

local function restante(id) return math.max(0, (fin[id] or 0) - os.clock()) end
local function mmss(s) s = math.floor(s); return string.format("%d:%02d", s // 60, s % 60) end

local function dibujar_rueda(W, H, k)
    local cx, cy = W * 0.5, H * 0.52
    local R, r0, rc = 175 * k, 70 * k, 66 * k
    local anim = math.min(1, (os.clock() - menu.t_abre) / 0.12)       -- pequeña entrada
    R = R * (0.85 + 0.15 * anim)
    draw.filled_circle(cx, cy, R + 4 * k, C.fondo, 64)
    draw.outline_circle(cx, cy, R + 4 * k, C.oro, 64)
    -- sector seleccionado
    local a = MENU[menu.sel]
    local ang = DIR[a.id]
    sector(cx, cy, r0, R, ang - 45, ang + 45, C.sel)
    -- separadores en diagonal
    for _, d in ipairs({ 45, 135, 225, 315 }) do
        local t = math.rad(d)
        draw.line(cx + math.cos(t) * r0, cy + math.sin(t) * r0, cx + math.cos(t) * R, cy + math.sin(t) * R, C.sep)
    end
    -- borde dorado del sector elegido
    for _, d in ipairs({ ang - 45, ang + 45 }) do
        local t = math.rad(d)
        draw.line(cx + math.cos(t) * r0, cy + math.sin(t) * r0, cx + math.cos(t) * R, cy + math.sin(t) * R, C.oro_claro)
    end
    -- un frasco por dirección
    for i, ac in ipairs(MENU) do
        local t = math.rad(DIR[ac.id])
        local px, py = cx + math.cos(t) * (R + r0) * 0.5, cy + math.sin(t) * (R + r0) * 0.5
        local quedan = usos[ac.id] or 0
        local elegido = (i == menu.sel)
        local col = quedan > 0 and COLOR_ACEITE[ac.id] or C.apagado
        if elegido then draw.outline_circle(px, py - 4 * k, 30 * k, C.oro_claro, 32) end
        frasco(px, py - 6 * k, (elegido and 1.9 or 1.6) * k, col)
        local cnt = "x" .. quedan
        if activo(ac.id) then cnt = cnt .. "  " .. mmss(restante(ac.id)) end
        texto(cnt, px, py + 22 * k, elegido and C.oro_claro or C.texto2, true, font_s)
    end
    -- centro: nombre, efecto y controles
    draw.filled_circle(cx, cy, rc, C.fondo2, 48)
    draw.outline_circle(cx, cy, rc, C.oro, 48)
    local f = caos() and 2 or 1
    texto((a.nombre:gsub("^Aceite ", "")), cx, cy - 30 * k, C.oro_claro, true, font)
    texto(EFECTO[a.id](f), cx, cy + 2 * k, f == 2 and C.caos or C.texto, true, font_s)
    texto("A aplicar   B cerrar", cx, cy + 24 * k, C.texto2, true, font_s)
    -- pie: el aceite del caos
    local pie = caos() and "Aceite del caos activo: el aceite que apliques se duplica"
        or "Aceite del caos: técnica de seda Aceite destructor"
    texto(pie, cx, cy + R + 14 * k, caos() and C.caos or C.texto2, true, font_s)
end

-- indicador permanente: aceite activo y aceite del caos, con anillo de tiempo
local caos_max = 0
local function dibujar_indicador(W, H, k)
    local x, y = W * 0.025, H * 0.30
    local r = 22 * k
    local fila = 0
    local function ficha(id, nombre, frac, linea2, col_txt)
        local cy = y + fila * 58 * k
        draw.filled_circle(x + r, cy, r + 3 * k, C.fondo, 32)
        draw.outline_circle(x + r, cy, r + 3 * k, C.oro, 32)
        arco(x + r, cy, r + 3 * k, math.max(0, math.min(1, frac)), COLOR_ACEITE[id], 2.2 * k)
        frasco(x + r, cy - 1 * k, 1.2 * k, COLOR_ACEITE[id])
        texto(nombre, x + 2 * r + 12 * k, cy - 18 * k, col_txt or C.texto, false, font_s)
        texto(linea2, x + 2 * r + 12 * k, cy + 1 * k, C.texto2, false, font_s)
        fila = fila + 1
    end
    for _, a in ipairs(MENU) do
        if activo(a.id) then
            local x2 = fuerza(a.id) == 2 and "  x2" or ""
            ficha(a.id, a.nombre .. x2, restante(a.id) / duracion_de(a.id), mmss(restante(a.id)), fuerza(a.id) == 2 and C.caos or nil)
        end
    end
    if caos() then
        local s = caos_segundos or 0
        if s > caos_max then caos_max = s end
        ficha("caos", "Aceite del caos", caos_max > 0 and s / caos_max or 1, caos_segundos and mmss(s) or "activo", C.caos)
    else
        caos_max = 0
    end
    if menu.msg and os.clock() < menu.msg_t then
        texto(menu.msg, x, y + fila * 58 * k - 10 * k, C.oro_claro, false, font_s)
    end
end

local function dibujar()
    menu_abierto_ref.v = menu.abierto
    local W, H = pantalla()
    local k = H / 1080
    local ok, e = pcall(function()
        if menu.abierto then dibujar_rueda(W, H, k) end
        dibujar_indicador(W, H, k)
    end)
    if not ok then diag.interfaz = tostring(e) else diag.interfaz = true end
end

-------------------------------------------------------------------- registro de acciones (solo anota)
-- Para encontrar la acción de la técnica de seda "Aceite destructor": anota las llamadas del
-- cazador que cambian de acción y los cambios de animación, y marca cuándo se activa el aceite.
local registro = {}                  -- últimos eventos
local acc_metodos = {}               -- funciones vigiladas
local function anotar(e)
    e.t = string.format("%.2f", os.clock())
    table.insert(registro, e)
    if #registro > 300 then table.remove(registro, 1) end
end
local function num(a) local ok, v = pcall(sdk.to_int64, a); return ok and (v & 0xFFFFFFFF) or "?" end

do
    local vistos = {}
    local t = td("snow.player.ShortSword")
    while t do
        local ok, ms = pcall(t.get_methods, t)
        if ok and ms then
            for _, m in ipairs(ms) do
                local n = m:get_name()
                local l = n:lower()
                if not vistos[n] and (l:find("changeaction") or l:find("actionrequest") or l:find("setaction")
                    or l:find("requestaction") or l:find("changemotion")) then
                    vistos[n] = true
                    local clave = t:get_full_name() .. "::" .. n
                    local okh = pcall(sdk.hook, m, function(args)
                        local p = jugador()
                        local yo = sdk.to_managed_object(args[2])
                        if p and yo and p:get_address() == yo:get_address() then
                            anotar({ f = clave, a1 = num(args[3]), a2 = num(args[4]), a3 = num(args[5]) })
                        end
                    end, function(r) return r end)
                    if okh then table.insert(acc_metodos, clave) end
                end
            end
        end
        t = t:get_parent_type()
    end
end

-- animación actual (capa 0 del componente via.motion.Motion del cazador)
local mot_prev, oil_prev, nodo_prev = nil, false, nil
local function componente(p, tipo)
    local go = p:call("get_GameObject")
    return go:call("getComponent(System.Type)", sdk.typeof(tipo))
end
local function capa_animacion(p)
    local ok, layer = pcall(function() return componente(p, "via.motion.Motion"):call("getLayer", 0) end)
    return ok and layer or nil
end
local function vigilar_animacion(p)
    local layer = capa_animacion(p)
    if layer then
        local okb, bank = pcall(layer.call, layer, "get_MotionBankID")
        local okm, id = pcall(layer.call, layer, "get_MotionID")
        local clave = tostring(okb and bank or "?") .. "/" .. tostring(okm and id or "?")
        if clave ~= mot_prev then mot_prev = clave; anotar({ animacion = clave }) end
    end
    -- nodo actual del árbol de comportamiento (la "acción" que decide el juego)
    local okt, bt = pcall(componente, p, "via.behaviortree.BehaviorTree")
    if okt and bt then
        local okn, nid = pcall(bt.call, bt, "getCurrentNodeID", 0)
        local okname, nname = pcall(bt.call, bt, "getCurrentNodeName", 0)
        local clave = tostring(okn and nid or "?") .. " " .. tostring(okname and nname or "")
        if clave ~= nodo_prev then nodo_prev = clave; anotar({ nodo = clave }) end
    end
    local okb, on = pcall(p.call, p, "get_IsOilBuff")
    on = okb and on or false
    if on and not oil_prev then anotar({ marca = "SE ACTIVA EL ACEITE DESTRUCTOR (técnica de seda)" }) end
    oil_prev = on
end

-- prueba: reproducir solo la animación de la técnica (banco 100, animación 183, vista en el registro)
local prueba_anim_resultado = "sin probar"
local function probar_animacion()
    local p = jugador()
    if not con_espada(p) then prueba_anim_resultado = "equipa Espada y escudo"; return end
    local layer = capa_animacion(p)
    if not layer then prueba_anim_resultado = "no encontré la capa de animación"; return end
    local intentos = {
        { "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)", { 100, 183, 0.0, 8.0, 2, 0 } },
        { "changeMotion(System.UInt32, System.UInt32, System.Single)", { 100, 183, 0.0 } },
    }
    local errores = {}
    for _, it in ipairs(intentos) do
        local ok, e = pcall(layer.call, layer, it[1], table.unpack(it[2]))
        if ok then prueba_anim_resultado = "OK con " .. it[1]; anotar({ prueba = prueba_anim_resultado }); return end
        table.insert(errores, tostring(e))
    end
    prueba_anim_resultado = "falló: " .. table.concat(errores, " | ")
end

-------------------------------------------------------------------- informe de diagnóstico
local function informe()
    local r = {
        version = "2",
        piezas = diag,
        ojo_mental = { id = id_ojo, nombre = nombre_ojo },
        afinidad_juego = afi.base,
        criticos = stats,
        tipos_critico = enum_vals(td("snow.hit.CriticalType")),
        consultas_habilidad = consultas,
        golpes = muestras,
        busqueda = {},
        campos_jugador = {},
        campos_mando = campos_mando,
        marca_ko_aprendida = marca_ko,
        tipos_marca = enum_vals(td("snow.enemy.EnemyDef.BaseHitMarkType")),
        tipos_hit_ui = enum_vals(td("snow.hit.HitUiType")),
        acciones_vigiladas = acc_metodos,
        registro_acciones = registro,
        metodos_accion = metodos(td("snow.player.ShortSword"), "action"),
        metodos_arbol = metodos(td("via.behaviortree.BehaviorTree"), nil),
        metodos_capa = metodos(td("via.motion.TreeLayer"), "motion"),
        prueba_animacion = prueba_anim_resultado,
        campo_stick_r = campo_stick_r,
        stick = stick,
    }
    -- dónde decide el juego los rebotes y los críticos
    local SS = td("snow.player.ShortSword")
    for _, pat in ipairs({ "crit", "hajiki", "repel", "bound", "deflect", "mind", "shingan", "sharp", "kireaji", "meat" }) do
        r.busqueda[pat] = metodos(SS, pat)
    end
    for _, f in ipairs(campos(SS)) do
        local l = f:get_name():lower()
        if l:find("crit") or l:find("hajiki") or l:find("sharp") or l:find("kireaji") or l:find("mind") then
            table.insert(r.campos_jugador, f:get_name() .. " : " .. f:get_type():get_full_name())
        end
    end
    local ok, e = pcall(json.dump_file, INFORME, r)
    return ok and "Informe guardado en reframework\\data\\" .. INFORME or ("Error: " .. tostring(e))
end

-------------------------------------------------------------------- bucle
local ojo_proximo, ojo_intentos, informe_auto = 0, 0, false
re.on_frame(function()
    local okf, ef = pcall(function()
        local st = estado_juego()
        if st == 2 and estado_prev ~= 2 then reiniciar() end      -- empieza una misión
        estado_prev = st
        if not id_ojo and st >= 1 and os.clock() > ojo_proximo and ojo_intentos < 20 then
            ojo_proximo = os.clock() + 5; ojo_intentos = ojo_intentos + 1     -- los textos tardan en cargar
            buscar_ojo()
            if not id_ojo then diag.precision = "no encontré la habilidad Ojo mental" end
        end
        manejar_menu()
        local p = jugador()
        if con_espada(p) then actualizar_caos(p); pcall(vigilar_animacion, p) end
        if con_espada(p) then leer_afinidad(p) end
        if cfg.informe_auto and not informe_auto and total_golpes >= 8 then informe_auto = true; informe() end
        dibujar()
    end)
    if not okf then diag.bucle = tostring(ef) end
end)

re.on_draw_ui(function()
    if not imgui.tree_node(NOMBRE) then return end
    imgui.text("Abrir los aceites: tecla " .. string.format("0x%X", cfg.tecla) .. "  o  " .. cfg.pad1 .. " + " .. cfg.pad2)
    local c
    c, cfg.tecla = imgui.input_text("Tecla (código VK, 116 = F5)", tostring(cfg.tecla)); cfg.tecla = tonumber(cfg.tecla) or 0x74
    if #NOMBRES_BOTON > 0 then
        local i1, i2 = 1, 1
        for i, n in ipairs(NOMBRES_BOTON) do if n == cfg.pad1 then i1 = i end; if n == cfg.pad2 then i2 = i end end
        c, i1 = imgui.combo("Botón que se mantiene", i1, NOMBRES_BOTON); cfg.pad1 = NOMBRES_BOTON[i1]
        c, i2 = imgui.combo("Botón que se pulsa", i2, NOMBRES_BOTON); cfg.pad2 = NOMBRES_BOTON[i2]
    else
        imgui.text_colored("No encontré los botones del mando (snow.Pad.Button); usa la tecla.", 0xFF0D4BFF)
    end
    c, cfg.usos = imgui.slider_int("Aceites por misión", cfg.usos, 1, 10)
    c, cfg.duracion = imgui.slider_int("Duración (s)", cfg.duracion, 30, 300)
    c, cfg.afinidad = imgui.slider_int("Afinidad (+%)", cfg.afinidad, 5, 60)
    c, cfg.destructor = imgui.slider_float("Destructor (x)", cfg.destructor, 1.0, 2.0)
    c, cfg.res_ko = imgui.slider_float("Resistencia: KO en cortes a la cabeza", cfg.res_ko, 0, 20)
    c, cfg.res_agotamiento = imgui.slider_float("Resistencia: agotamiento por golpe", cfg.res_agotamiento, 0, 20)
    c, cfg.res_duracion = imgui.slider_int("Resistencia: duración (s)", cfg.res_duracion, 15, 300)
    c, cfg.solo_mision = imgui.checkbox("Solo dentro de misiones", cfg.solo_mision)
    c, cfg.invertir_y = imgui.checkbox("Invertir arriba/abajo del stick en la rueda", cfg.invertir_y)
    imgui.text(string.format("Stick derecho: %.2f, %.2f  (lectura: %s)", stick.x or 0, stick.y or 0, stick.fuente))
    if imgui.button("Guardar configuración") then guardar() end
    imgui.same_line()
    if imgui.button("Rellenar aceites (prueba)") then reiniciar() end
    c, prueba_caos = imgui.checkbox("Prueba: aceite del caos siempre activo", prueba_caos)
    imgui.separator()
    imgui.text("Diagnóstico:")
    for _, k in ipairs({ "golpe", "afinidad", "destructor", "resistencia", "precision", "caos", "interfaz", "camara", "bucle" }) do
        local v = diag[k]
        local t = v == true and "OK" or v == nil and "sin probar" or tostring(v)
        imgui.text_colored("  " .. k .. ": " .. t, v == true and 0xFF96E126 or v == nil and 0xFFAEAEAE or 0xFF0D4BFF)
    end
    imgui.text("Ojo mental: " .. (nombre_ojo and (nombre_ojo .. " (id " .. id_ojo .. ")") or "no encontrado"))
    imgui.text("Campos de tambaleo/rotura: " .. (#campos_rotura > 0 and table.concat(campos_rotura, ", ") or "ninguno"))
    imgui.text("Golpes registrados: " .. total_golpes .. " (el informe guarda los 8 últimos)")
    imgui.text("Registro de acciones: " .. #registro .. " eventos, animación " .. tostring(mot_prev))
    imgui.text("Nodo actual: " .. tostring(nodo_prev))
    if imgui.button("Prueba: reproducir la animación de Aceite destructor") then probar_animacion() end
    imgui.text("Resultado: " .. prueba_anim_resultado)
    local MODOS = { "nodo", "solo", "ninguna" }
    local NOMBRES_MODO = { "Acción completa de la técnica", "Solo la animación", "Sin animación" }
    local im = 1
    for i, m in ipairs(MODOS) do if m == cfg.animacion then im = i end end
    c, im = imgui.combo("Animación al aplicar un aceite", im, NOMBRES_MODO); cfg.animacion = MODOS[im]
    imgui.text("Última animación: " .. anim.resultado)
    local function pct(a, b) return b > 0 and math.floor(a * 100 / b) or 0 end
    imgui.text(string.format("Críticos sin aceite afinidad: %d de %d golpes (%d por ciento)",
        stats.crit - stats.crit_aceite, stats.golpes - stats.golpes_aceite,
        pct(stats.crit - stats.crit_aceite, stats.golpes - stats.golpes_aceite)))
    imgui.text(string.format("Críticos con aceite afinidad: %d de %d golpes (%d por ciento)",
        stats.crit_aceite, stats.golpes_aceite, pct(stats.crit_aceite, stats.golpes_aceite)))
    if imgui.button("Reiniciar contador de críticos") then stats = { golpes = 0, crit = 0, golpes_aceite = 0, crit_aceite = 0 } end
    c, prueba_dano = imgui.checkbox("Prueba: duplicar el daño (solo para comprobar, luego desactívalo)", prueba_dano)
    if imgui.button("Generar informe de diagnóstico") then aviso(informe()) end
    imgui.tree_pop()
end)
