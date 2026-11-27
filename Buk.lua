--[[
    Buk  |  by Nobody  |  v3.3
    UI  : WindUI
    Abas: Player | Visual | Lock On | Settings
    Menu: RightShift (pode ser trocado em Settings > Menu Key)

    Novidades da v3.5:
      - Punch Jump zera a contagem mais rápido (600 ms por padrão) e também
        quando você faz outro golpe no meio (skill, dash, bloqueio, botão
        de skill no celular). Dá pra desligar em "Reset On Other Moves"

    Novidades da v3.4:
      - Punch Jump (aba Player): depois de X socos seguidos (padrão 3) o
        personagem pula sozinho, igual ao TSB. No celular, use o botão
        "Set M1 Button" uma vez para o script aprender qual é o botão de soco

    Novidades da v3.3:
      - Ponto do Lock On sem preto: só uma bolinha branca, bem menor
        (slider Dot Size de volta em Lock On > Camera, bem pequeno)
      - Botão LOCK ON redesenhado: ícone de mira, borda que fica verde ao
        travar, mostra o nome do alvo e encolhe um pouco ao tocar

    Novidades da v3.2:
      - Removidos: JumpPower, Noclip e Anti-AFK (ficou o Infinite Jump)
      - WalkSpeed com limite de 120

    Novidades da v3.1:
      - WalkSpeed de verdade: aplicado antes da física, no Heartbeat e na
        hora que o jogo mexer; com hookmetamethod o jogo nem consegue
        resetar a velocidade durante soco/stun

    v3.0: TP Walk trocado por WalkSpeed, abas Player/Visual/Lock On/Settings,
    Fullbright e FOV
]]

local VERSION = "3.5"

--------------------------------------------------------------------
-- Evita rodar duas vezes: descarrega a versão anterior primeiro
--------------------------------------------------------------------
local env = (getgenv and getgenv()) or _G
if env.Buk_Unload then
    pcall(env.Buk_Unload)
    task.wait(0.6)
end

--------------------------------------------------------------------
-- Serviços
--------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local Lighting         = game:GetService("Lighting")
local TweenService     = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer

local floor, min, max, clamp = math.floor, math.min, math.max, math.clamp

--------------------------------------------------------------------
-- WindUI (2 links, 2 tentativas)
--------------------------------------------------------------------
local function loadWindUI()
    local urls = {
        "https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua",
        "https://github.com/Footagesus/WindUI/releases/latest/download/main.lua",
    }
    for attempt = 1, 2 do
        for _, url in ipairs(urls) do
            local ok, lib = pcall(function()
                return loadstring(game:HttpGet(url))()
            end)
            if ok and type(lib) == "table" then
                return lib
            end
        end
        if attempt < 2 then
            task.wait(1)
        end
    end
    return nil
end

local WindUI = loadWindUI()
if not WindUI then
    warn("[Buk] Não foi possível carregar a WindUI.")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title    = "Buk",
            Text     = "Falha ao carregar a interface. Verifique sua internet e execute de novo.",
            Duration = 6,
        })
    end)
    return
end

--------------------------------------------------------------------
-- Tema "Darker"
--------------------------------------------------------------------
WindUI:AddTheme({
    Name        = "Darker",
    Background  = Color3.fromHex("#060608"),
    Accent      = Color3.fromHex("#0d0d11"),
    Dialog      = Color3.fromHex("#09090c"),
    Outline     = Color3.fromHex("#26262d"),
    Text        = Color3.fromHex("#f4f4f5"),
    Placeholder = Color3.fromHex("#71717a"),
    Button      = Color3.fromHex("#2a2a31"),
    Icon        = Color3.fromHex("#a1a1aa"),
    Toggle      = Color3.fromHex("#22c55e"),
    Slider      = Color3.fromHex("#0091ff"),
    Checkbox    = Color3.fromHex("#0091ff"),
    Primary     = Color3.fromHex("#0091ff"),
    PanelBackground             = Color3.fromHex("#ffffff"),
    PanelBackgroundTransparency = 0.97,
    LabelBackground             = Color3.fromHex("#ffffff"),
    LabelBackgroundTransparency = 0.97,
})

WindUI.TransparencyValue = 0.2 -- 0 = opaco | 1 = invisível

--------------------------------------------------------------------
-- Janela (menor no celular)
--------------------------------------------------------------------
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local Window = WindUI:CreateWindow({
    Title         = "Buk",
    Author        = "by Nobody",
    Icon          = "box",
    Folder        = "Buk", -- pasta usada para salvar as configurações
    Theme         = "Darker",
    Transparent   = true,
    Size          = isMobile and UDim2.fromOffset(560, 340) or UDim2.fromOffset(580, 460),
    SideBarWidth  = isMobile and 150 or 180,
    HideSearchBar = true,
    ToggleKey     = Enum.KeyCode.RightShift,
    OpenButton    = {
        Title     = "Buk",
        Enabled   = true,
        Draggable = true,
        Color     = ColorSequence.new(
            Color3.fromHex("#0091ff"),
            Color3.fromHex("#7c3aed")
        ),
    },
    User = {
        Enabled   = true,
        Anonymous = false,
    },
})

if not Window then
    warn("[Buk] Já existe uma janela WindUI aberta.")
    return
end

pcall(function()
    Window:Tag({
        Title  = "v" .. VERSION,
        Color  = Color3.fromHex("#0091ff"),
        Border = true,
    })
end)

--------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------
local Connections = {}
local Unloaded    = false
local Config      = nil
local Ready       = false -- vira true depois que a config salva foi carregada
local Warned      = {}

local function notify(content, icon, duration)
    pcall(function()
        WindUI:Notify({
            Title    = "Buk",
            Content  = content,
            Icon     = icon or "info",
            Duration = duration or 3,
        })
    end)
end

local function warnOnce(tag, err)
    if not Warned[tag] then
        Warned[tag] = true
        warn("[Buk] " .. tag .. ": " .. tostring(err))
    end
end

local function connect(signal, callback)
    local conn = signal:Connect(callback)
    table.insert(Connections, conn)
    return conn
end

-- Conecta um loop com proteção de erro (um erro não derruba o resto)
local function loop(signal, tag, fn)
    return connect(signal, function(...)
        local ok, err = pcall(fn, ...)
        if not ok then
            warnOnce(tag, err)
        end
    end)
end

-- Auto-save: espera 2s sem mudanças e então salva (sem spam de notificação)
local saveToken = 0

local function queueSave()
    if not Ready or not Config or Unloaded then
        return
    end
    saveToken = saveToken + 1
    local token = saveToken
    task.delay(2, function()
        if token ~= saveToken or Unloaded or not Config then
            return
        end
        pcall(function()
            Config:Save()
        end)
    end)
end

-- Personagem em cache: evita FindFirstChild a cada frame
local Rig = { Char = nil, Hum = nil, Root = nil }

local function getRig()
    local char = LocalPlayer.Character
    if not char then
        return nil, nil
    end
    if Rig.Char ~= char then
        Rig.Char, Rig.Hum, Rig.Root = char, nil, nil
    end
    if not Rig.Hum or not Rig.Hum.Parent then
        Rig.Hum = char:FindFirstChildOfClass("Humanoid")
    end
    if not Rig.Root or not Rig.Root.Parent then
        Rig.Root = char:FindFirstChild("HumanoidRootPart")
    end
    return Rig.Hum, Rig.Root
end

local function applyMenuKey(value)
    local key = nil
    if typeof(value) == "EnumItem" then
        key = value
    elseif type(value) == "string" then
        local ok, result = pcall(function()
            return Enum.KeyCode[value]
        end)
        if ok then
            key = result
        end
    end
    if key then
        pcall(function()
            Window:SetToggleKey(key)
        end)
    end
end

--------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------
local State = {
    WalkSpeedOn  = false,
    WalkSpeed    = 32,
    InfiniteJump = false,
    PunchJump    = true,
    FovOn        = false,
    Fov          = 70,
    OrigFov      = 70,
    Fullbright   = false,
}

local ESP = {
    Name         = false,
    Health       = false,
    Tracer       = false,
    Box          = false,
    TeamCheck    = false,
    ShowDistance = true,
    MaxDistance  = 5000,
    Color        = Color3.fromRGB(255, 70, 70),
    Objects      = {},
    Active       = false,
}

--------------------------------------------------------------------
-- Player: WalkSpeed
--------------------------------------------------------------------
-- O valor é aplicado todo frame E na hora em que o jogo tenta mudar.
-- A velocidade original do jogo fica guardada e volta quando você
-- desliga a opção.
local Orig = {
    Hum   = nil,
    Speed = 16,
    Conns = {},
}

-- Hook compartilhado (fica no env para não empilhar hooks se rodar de novo).
-- Bloqueia o JOGO de mudar o WalkSpeed do seu Humanoid enquanto a opção
-- está ligada. Nossas próprias escritas passam normalmente.
local Hook = env.Buk_Hook
if not Hook then
    Hook = { Installed = false, On = false, Hum = nil, Self = false, Seen = nil }
    env.Buk_Hook = Hook
end
Hook.On, Hook.Hum, Hook.Self, Hook.Seen = false, nil, false, nil

local function installHook()
    if Hook.Installed or type(hookmetamethod) ~= "function" then
        return
    end
    local wrap  = type(newcclosure) == "function" and newcclosure or function(f) return f end
    local isOwn = type(checkcaller) == "function" and checkcaller or function() return false end

    local ok = pcall(function()
        local old
        old = hookmetamethod(game, "__newindex", wrap(function(self, key, value)
            if key == "WalkSpeed" and Hook.On and not Hook.Self
                and self == Hook.Hum and not isOwn() then
                Hook.Seen = value -- guarda o que o jogo quis colocar
                return
            end
            return old(self, key, value)
        end))
    end)
    if ok then
        Hook.Installed = true
    else
        warnOnce("WalkSpeed", "hookmetamethod indisponível, usando só o reaplicar")
    end
end

local function writeSpeed(hum, value)
    Hook.Self = true
    pcall(function()
        hum.WalkSpeed = value
    end)
    Hook.Self = false
end

local function disconnectOrig()
    for _, conn in ipairs(Orig.Conns) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    Orig.Conns = {}
end

local function captureOriginals(hum)
    disconnectOrig()

    Orig.Hum   = hum
    Orig.Speed = hum.WalkSpeed

    -- Se o jogo mudar o valor: guarda como novo "original" e reaplica o nosso
    Orig.Conns[1] = hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
        local v = hum.WalkSpeed
        if State.WalkSpeedOn then
            if v ~= State.WalkSpeed then
                Orig.Speed = v
                writeSpeed(hum, State.WalkSpeed)
            end
        else
            Orig.Speed = v
        end
    end)

end

local function applyMovement()
    local hum = getRig()
    if not hum then
        return
    end
    if Orig.Hum ~= hum then
        captureOriginals(hum)
    end

    Hook.Hum = hum
    Hook.On  = State.WalkSpeedOn

    if State.WalkSpeedOn and hum.WalkSpeed ~= State.WalkSpeed then
        writeSpeed(hum, State.WalkSpeed)
    end
end

local function restoreSpeed()
    local hum = Orig.Hum
    if not hum or not hum.Parent then
        return
    end
    -- o último valor que o jogo tentou colocar vira o "normal"
    if Hook.Seen ~= nil then
        Orig.Speed = Hook.Seen
        Hook.Seen  = nil
    end
    writeSpeed(hum, Orig.Speed)
end

local function setWalkSpeed(state)
    State.WalkSpeedOn = state
    if state then
        installHook()
        applyMovement()
    else
        Hook.On = false
        restoreSpeed()
    end
end

--------------------------------------------------------------------
-- Visual do mundo: Fullbright e FOV
--------------------------------------------------------------------
local LightOrig = nil

local function applyFullbright()
    Lighting.Brightness     = 2
    Lighting.ClockTime      = 14
    Lighting.FogEnd         = 100000
    Lighting.GlobalShadows  = false
    Lighting.Ambient        = Color3.fromRGB(178, 178, 178)
    Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
end

local function setFullbright(state)
    if state then
        if not LightOrig then
            LightOrig = {
                Brightness     = Lighting.Brightness,
                ClockTime      = Lighting.ClockTime,
                FogEnd         = Lighting.FogEnd,
                GlobalShadows  = Lighting.GlobalShadows,
                Ambient        = Lighting.Ambient,
                OutdoorAmbient = Lighting.OutdoorAmbient,
            }
        end
        State.Fullbright = true
        applyFullbright()
    else
        State.Fullbright = false
        if LightOrig then
            for prop, value in pairs(LightOrig) do
                pcall(function()
                    Lighting[prop] = value
                end)
            end
            LightOrig = nil
        end
    end
end

local function setFov(state)
    local cam = Workspace.CurrentCamera
    if state then
        if cam and not State.FovOn then
            State.OrigFov = cam.FieldOfView
        end
        State.FovOn = true
    else
        if State.FovOn and cam then
            cam.FieldOfView = State.OrigFov
        end
        State.FovOn = false
    end
end

--------------------------------------------------------------------
-- Loops do Player / Visual
--------------------------------------------------------------------
loop(RunService.Heartbeat, "Movement", function()
    applyMovement()
    if State.Fullbright then
        applyFullbright()
    end
end)

-- Antes da física: é aqui que a velocidade precisa estar certa
loop(RunService.Stepped, "WalkSpeed", applyMovement)

loop(RunService.RenderStepped, "FOV", function()
    if not State.FovOn then
        return
    end
    local cam = Workspace.CurrentCamera
    if cam and cam.FieldOfView ~= State.Fov then
        cam.FieldOfView = State.Fov
    end
end)

-- Infinite Jump
connect(UserInputService.JumpRequest, function()
    if not State.InfiniteJump then
        return
    end
    local hum = getRig()
    if hum and hum.Health > 0 then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

--------------------------------------------------------------------
-- Punch Jump: depois de X socos (M1) seguidos o personagem pula
--------------------------------------------------------------------
local PUNCH_BTN_FILE = "Buk/PunchButton.txt"

local Punch = {
    Count       = 0,
    LastHit     = 0,
    LastJump    = 0,
    Needed      = 3,     -- quantos socos até pular
    Window      = 0.6,   -- segundos máximos entre um soco e o outro
    ResetOnMove = true,  -- outro golpe no meio zera a contagem
    Calibrating = false,
    CalToken    = 0,
    ButtonPath  = nil,   -- caminho do botão de soco (celular)
}

local function loadPunchButton()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return
    end
    local ok, text = pcall(function()
        if isfile(PUNCH_BTN_FILE) then
            return readfile(PUNCH_BTN_FILE)
        end
        return nil
    end)
    if ok and type(text) == "string" and text ~= "" then
        Punch.ButtonPath = text
    end
end

local function savePunchButton()
    if type(writefile) ~= "function" or not Punch.ButtonPath then
        return
    end
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("Buk") then
            makefolder("Buk")
        end
        writefile(PUNCH_BTN_FILE, Punch.ButtonPath)
    end)
end

loadPunchButton()

-- Caminho do objeto dentro do PlayerGui (ex.: "Hotbar/Buttons/M1")
local function guiPath(obj, root)
    local parts = {}
    while obj and obj ~= root do
        table.insert(parts, 1, obj.Name)
        obj = obj.Parent
    end
    return table.concat(parts, "/")
end

local function guiHitsAt(position)
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return {}, nil
    end
    local ok, hits = pcall(function()
        return pg:GetGuiObjectsAtPosition(position.X, position.Y)
    end)
    return (ok and hits) or {}, pg
end

local function isOurs(obj)
    return obj:FindFirstAncestor("TouchGui") ~= nil -- joystick e botão de pulo do Roblox
        or obj:FindFirstAncestor("BukLockOn") ~= nil
end

-- O toque caiu no botão de soco do jogo?
local function touchedPunchButton(position)
    local hits, pg = guiHitsAt(position)
    if not pg then
        return false
    end

    if Punch.ButtonPath then
        for _, obj in ipairs(hits) do
            if guiPath(obj, pg) == Punch.ButtonPath then
                return true
            end
        end
        return false
    end

    -- Sem calibrar: qualquer botão do jogo conta (pode pegar skills também)
    for _, obj in ipairs(hits) do
        if obj:IsA("GuiButton") and not isOurs(obj) then
            return true
        end
    end
    return false
end

-- O toque caiu em outro botão de ação do jogo (skill, dash...), que não é o soco?
local function touchedOtherAction(position)
    if not Punch.ButtonPath then
        return false -- sem calibrar não dá pra separar soco de skill
    end
    local hits, pg = guiHitsAt(position)
    if not pg or #hits == 0 then
        return false
    end

    local cam    = Workspace.CurrentCamera
    local screen = cam and cam.ViewportSize or Vector2.new(1280, 720)

    for _, obj in ipairs(hits) do
        if guiPath(obj, pg) == Punch.ButtonPath then
            return false
        end
    end
    for _, obj in ipairs(hits) do
        if not isOurs(obj) then
            local size = obj.AbsoluteSize
            local small = size.X < screen.X * 0.4 and size.Y < screen.Y * 0.4
            if small and (obj:IsA("GuiButton") or obj.Active) then
                return true
            end
        end
    end
    return false
end

-- Calibração: o próximo toque num botão do jogo vira o "botão de soco"
local function calibrateWith(position)
    local hits, pg = guiHitsAt(position)
    if not pg then
        return false
    end

    local cam    = Workspace.CurrentCamera
    local screen = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local pick   = nil

    for _, obj in ipairs(hits) do
        if obj:IsA("GuiButton") and not isOurs(obj) then
            pick = obj
            break
        end
    end
    if not pick then
        for _, obj in ipairs(hits) do
            local size = obj.AbsoluteSize
            if not isOurs(obj) and size.X < screen.X * 0.4 and size.Y < screen.Y * 0.4 then
                pick = obj
                break
            end
        end
    end
    if not pick then
        return false
    end

    Punch.ButtonPath  = guiPath(pick, pg)
    Punch.Calibrating = false
    savePunchButton()
    notify("Botão de soco salvo: " .. pick.Name, "check", 3)
    return true
end

local function startPunchCalibration()
    Punch.Calibrating = true
    Punch.CalToken    = Punch.CalToken + 1
    local token = Punch.CalToken
    notify("Feche o menu e toque no botão de soco (M1) do jogo. Você tem 15 segundos.", "info", 6)
    task.delay(15, function()
        if Punch.Calibrating and Punch.CalToken == token then
            Punch.Calibrating = false
            notify("Tempo esgotado. Tente de novo.", "x", 3)
        end
    end)
end

local KEYS_NO_RESET = {
    [Enum.KeyCode.W]            = true,
    [Enum.KeyCode.A]            = true,
    [Enum.KeyCode.S]            = true,
    [Enum.KeyCode.D]            = true,
    [Enum.KeyCode.Up]           = true,
    [Enum.KeyCode.Down]         = true,
    [Enum.KeyCode.Left]         = true,
    [Enum.KeyCode.Right]        = true,
    [Enum.KeyCode.LeftShift]    = true,
    [Enum.KeyCode.RightShift]   = true,
    [Enum.KeyCode.LeftControl]  = true,
    [Enum.KeyCode.RightControl] = true,
    [Enum.KeyCode.LeftAlt]      = true,
    [Enum.KeyCode.RightAlt]     = true,
    [Enum.KeyCode.Unknown]      = true,
}

local BLOCKED_STATES = {
    [Enum.HumanoidStateType.Dead]     = true,
    [Enum.HumanoidStateType.Seated]   = true,
    [Enum.HumanoidStateType.Physics]  = true,
    [Enum.HumanoidStateType.Ragdoll]  = true,
}

local function punchJump()
    local hum = getRig()
    if not hum or hum.Health <= 0 then
        return
    end
    if os.clock() - Punch.LastJump < 0.35 then
        return
    end
    if BLOCKED_STATES[hum:GetState()] then
        return
    end
    -- só pula no chão (com o Infinite Jump ligado pula até no ar)
    if hum.FloorMaterial == Enum.Material.Air and not State.InfiniteJump then
        return
    end

    Punch.LastJump = os.clock()

    -- Se o jogo zerou o pulo durante o soco, usa um valor normal só nesse pulo
    local prop     = hum.UseJumpPower and "JumpPower" or "JumpHeight"
    local fallback = hum.UseJumpPower and 50 or 7.2
    local original = hum[prop]
    local forced   = original <= 0
    if forced then
        pcall(function()
            hum[prop] = fallback
        end)
    end

    hum:ChangeState(Enum.HumanoidStateType.Jumping)

    if forced then
        task.delay(0.15, function()
            pcall(function()
                hum[prop] = original
            end)
        end)
    end
end

local function registerPunch()
    if not State.PunchJump then
        return
    end
    local now = os.clock()
    if now - Punch.LastHit > Punch.Window then
        Punch.Count = 0
    end
    Punch.LastHit = now
    Punch.Count   = Punch.Count + 1

    if Punch.Count >= Punch.Needed then
        Punch.Count = 0
        punchJump()
    end
end

connect(UserInputService.InputBegan, function(input, processed)
    local kind    = input.UserInputType
    local isTouch = kind == Enum.UserInputType.Touch
    local isClick = kind == Enum.UserInputType.MouseButton1

    local ok, err = pcall(function()
        -- Outro golpe no meio (skill, dash, bloqueio): zera a contagem
        if State.PunchJump and Punch.ResetOnMove and not Punch.Calibrating then
            if kind == Enum.UserInputType.Keyboard then
                if not UserInputService:GetFocusedTextBox() and not KEYS_NO_RESET[input.KeyCode] then
                    Punch.Count = 0
                end
                return
            elseif kind == Enum.UserInputType.MouseButton2 then
                Punch.Count = 0
                return
            end
        end

        if not isTouch and not isClick then
            return
        end

        if Punch.Calibrating then
            if isTouch or processed then
                calibrateWith(input.Position)
            end
            return
        end

        if not State.PunchJump then
            return
        end

        if isClick then
            if not processed then -- clique no mundo, não em botão/chat
                registerPunch()
            end
        elseif touchedPunchButton(input.Position) then
            registerPunch()
        elseif Punch.ResetOnMove and touchedOtherAction(input.Position) then
            Punch.Count = 0
        end
    end)
    if not ok then
        warnOnce("PunchJump", err)
    end
end)

-- Zera a contagem ao respawnar
connect(LocalPlayer.CharacterAdded, function()
    Punch.Count = 0
end)

--------------------------------------------------------------------
-- ESP (usa a Drawing API do executor)
--------------------------------------------------------------------
local HAS_DRAWING = type(Drawing) == "table" and type(Drawing.new) == "function"

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GREEN = Color3.fromRGB(0, 255, 0)
local RED   = Color3.fromRGB(255, 0, 0)

-- Cada "slot" é um desenho. Só é criado quando o recurso está ligado.
-- O 3º valor (true) indica que o desenho usa a cor escolhida no ESP.
local SLOT_SPEC = {
    Name       = { "Text", { Size = 13, Font = 2, Center = true, Outline = true, Color = WHITE } },
    HealthBack = { "Line", { Thickness = 4, Color = BLACK } },
    Health     = { "Line", { Thickness = 2, Color = GREEN } },
    Tracer     = { "Line", { Thickness = 1 }, true },
}

local CORNER_SLOTS = {}
for i = 1, 8 do
    local slot = "Corner" .. i
    CORNER_SLOTS[i] = slot
    SLOT_SPEC[slot] = { "Line", { Thickness = 2 }, true }
end

local FEATURE_SLOTS = {
    Name   = { "Name" },
    Health = { "HealthBack", "Health" },
    Tracer = { "Tracer" },
    Box    = CORNER_SLOTS,
}

local function newDrawing(class, props)
    local d = Drawing.new(class)
    for key, value in pairs(props) do
        pcall(function()
            d[key] = value
        end)
    end
    return d
end

local function killDrawing(d)
    pcall(function()
        if d.Remove then
            d:Remove()
        elseif d.Destroy then
            d:Destroy()
        end
    end)
end

local function createObject(plr)
    local obj = {
        D        = {}, -- desenhos já criados, por slot
        Vis      = {}, -- quais estão visíveis agora
        LastText = "",
        Char     = nil,
        Hum      = nil,
        Root     = nil,
        Head     = nil,
    }
    ESP.Objects[plr] = obj
    return obj
end

local function createDrawing(obj, slot)
    local spec = SLOT_SPEC[slot]
    local d = newDrawing(spec[1], spec[2])
    if spec[3] then
        pcall(function()
            d.Color = ESP.Color
        end)
    end
    obj.D[slot] = d
    return d
end

-- Liga/desliga um desenho. Retorna o desenho quando ligado (senão nil).
local function setVis(obj, slot, on)
    local d = obj.D[slot]
    if on then
        if not d then
            d = createDrawing(obj, slot)
        end
        if not obj.Vis[slot] then
            obj.Vis[slot] = true
            d.Visible = true
        end
        return d
    end
    if d and obj.Vis[slot] then
        obj.Vis[slot] = false
        d.Visible = false
    end
    return nil
end

local function hideObject(obj)
    for slot, shown in pairs(obj.Vis) do
        if shown then
            obj.Vis[slot] = false
            local d = obj.D[slot]
            if d then
                d.Visible = false
            end
        end
    end
end

local function freeSlot(obj, slot)
    local d = obj.D[slot]
    if d then
        obj.D[slot] = nil
        killDrawing(d)
    end
    obj.Vis[slot] = nil
    if slot == "Name" then
        obj.LastText = ""
    end
end

-- Quando um recurso é desligado, apaga os desenhos dele da memória
local function freeFeature(key)
    local slots = FEATURE_SLOTS[key]
    if not slots then
        return
    end
    for _, obj in pairs(ESP.Objects) do
        for _, slot in ipairs(slots) do
            freeSlot(obj, slot)
        end
    end
end

local function removeObject(plr)
    local obj = ESP.Objects[plr]
    if not obj then
        return
    end
    ESP.Objects[plr] = nil

    for _, d in pairs(obj.D) do
        killDrawing(d)
    end
    obj.D, obj.Vis = {}, {}
end

local function clearESP()
    for plr in pairs(ESP.Objects) do
        removeObject(plr)
    end
end

local function applyESPColor()
    for _, obj in pairs(ESP.Objects) do
        for slot, d in pairs(obj.D) do
            if SLOT_SPEC[slot][3] then
                pcall(function()
                    d.Color = ESP.Color
                end)
            end
        end
    end
end

local function v2(x, y)
    return Vector2.new(floor(x), floor(y))
end

local function setLine(line, x1, y1, x2, y2)
    line.From = v2(x1, y1)
    line.To   = v2(x2, y2)
end

-- Atualiza o cache de Humanoid / Root / Head do jogador
local function syncRig(obj, plr)
    local char = plr.Character
    if char ~= obj.Char then
        obj.Char, obj.Hum, obj.Root, obj.Head = char, nil, nil, nil
    end
    if not char then
        return false
    end
    if not obj.Hum or not obj.Hum.Parent then
        obj.Hum = char:FindFirstChildOfClass("Humanoid")
    end
    if not obj.Root or not obj.Root.Parent then
        obj.Root = char:FindFirstChild("HumanoidRootPart")
    end
    if not obj.Head or not obj.Head.Parent then
        obj.Head = char:FindFirstChild("Head")
    end
    return obj.Hum ~= nil and obj.Root ~= nil
end

local function updateObject(plr, obj, camera, origin, viewport)
    if not syncRig(obj, plr) then
        hideObject(obj)
        return
    end

    local hum, root, head = obj.Hum, obj.Root, obj.Head

    if hum.Health <= 0 then
        hideObject(obj)
        return
    end

    if ESP.TeamCheck and plr.Team ~= nil and plr.Team == LocalPlayer.Team then
        hideObject(obj)
        return
    end

    local rootPos = root.Position
    local dist = (origin - rootPos).Magnitude
    if dist > ESP.MaxDistance then
        hideObject(obj)
        return
    end

    -- Caixa 2D a partir do topo da cabeça e dos pés (serve para R6 e R15)
    local topWorld
    if head then
        topWorld = head.Position + Vector3.new(0, head.Size.Y / 2 + 0.1, 0)
    else
        topWorld = rootPos + Vector3.new(0, 2.6, 0)
    end

    local feet
    if hum.RigType == Enum.HumanoidRigType.R6 then
        feet = 3
    else
        feet = max(hum.HipHeight + root.Size.Y / 2, 2.5)
    end
    local botWorld = rootPos - Vector3.new(0, feet + 0.1, 0)

    local top = camera:WorldToViewportPoint(topWorld)
    local bot = camera:WorldToViewportPoint(botWorld)

    -- Z <= 0: o jogador está atrás da câmera
    if top.Z <= 0 or bot.Z <= 0 then
        hideObject(obj)
        return
    end

    local topY    = min(top.Y, bot.Y)
    local botY    = max(top.Y, bot.Y)
    local height  = botY - topY
    local width   = height * 0.55
    local centerX = (top.X + bot.X) / 2
    local left    = centerX - width / 2
    local right   = centerX + width / 2

    -- Esp Name
    local nameD = setVis(obj, "Name", ESP.Name)
    if nameD then
        local label = plr.DisplayName
        if ESP.ShowDistance then
            label = label .. " [" .. floor(dist) .. "m]"
        end
        if obj.LastText ~= label then
            obj.LastText = label
            nameD.Text   = label
        end
        nameD.Position = v2(centerX, topY - 17)
    end

    -- Esp Health (barra vertical à esquerda da caixa)
    local back = setVis(obj, "HealthBack", ESP.Health)
    local bar  = setVis(obj, "Health", ESP.Health)
    if back and bar then
        local pct  = clamp(hum.Health / max(hum.MaxHealth, 1), 0, 1)
        local barX = left - 5
        setLine(back, barX, botY + 1, barX, topY - 1)
        setLine(bar, barX, botY, barX, botY - height * pct)
        bar.Color = RED:Lerp(GREEN, pct)
    end

    -- Esp Line Bottom (do centro inferior da tela até os pés do jogador)
    local tracer = setVis(obj, "Tracer", ESP.Tracer)
    if tracer then
        setLine(tracer, viewport.X / 2, viewport.Y, centerX, botY)
    end

    -- Esp Box Corner (apenas os cantos da caixa)
    local c = {}
    for i = 1, 8 do
        c[i] = setVis(obj, CORNER_SLOTS[i], ESP.Box)
    end
    if c[1] then
        local len = max(width * 0.3, 3)
        -- topo esquerdo
        setLine(c[1], left,  topY, left + len,  topY)
        setLine(c[2], left,  topY, left,        topY + len)
        -- topo direito
        setLine(c[3], right, topY, right - len, topY)
        setLine(c[4], right, topY, right,       topY + len)
        -- base esquerda
        setLine(c[5], left,  botY, left + len,  botY)
        setLine(c[6], left,  botY, left,        botY - len)
        -- base direita
        setLine(c[7], right, botY, right - len, botY)
        setLine(c[8], right, botY, right,       botY - len)
    end
end

local function renderESP()
    local anyOn = ESP.Name or ESP.Health or ESP.Tracer or ESP.Box

    -- Tudo desligado: remove os desenhos e não gasta nada
    if not anyOn then
        if ESP.Active then
            ESP.Active = false
            clearESP()
        end
        return
    end
    ESP.Active = true

    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local origin = camera.CFrame.Position
    local _, myRoot = getRig()
    if myRoot then
        origin = myRoot.Position
    end

    local viewport = camera.ViewportSize

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local obj = ESP.Objects[plr] or createObject(plr)
            updateObject(plr, obj, camera, origin, viewport)
        end
    end
end

if HAS_DRAWING then
    local espErrors = 0

    connect(RunService.RenderStepped, function()
        local ok, err = pcall(renderESP)
        if ok then
            espErrors = 0
            return
        end

        -- Rede de segurança: se falhar várias vezes seguidas, desliga o ESP
        espErrors = espErrors + 1
        warnOnce("ESP", err)
        if espErrors >= 10 then
            espErrors = 0
            ESP.Name, ESP.Health, ESP.Tracer, ESP.Box = false, false, false, false
            pcall(clearESP)
            notify("O ESP foi desativado por causa de um erro (veja o console).", "x", 5)
        end
    end)

    connect(Players.PlayerRemoving, removeObject)
end

local drawingWarned = false

local function setESP(key, state)
    state = state and true or false

    if state and not HAS_DRAWING then
        if not drawingWarned then
            drawingWarned = true
            notify("Seu executor não suporta a Drawing API (necessária para o ESP).", "info", 4)
        end
        return
    end

    ESP[key] = state
    if not state then
        freeFeature(key)
    end
end

--------------------------------------------------------------------
-- Lock On (botão na tela: trava no player mais perto)
--------------------------------------------------------------------
-- * Um botão "LOCK ON" fica na tela (dá pra arrastar).
-- * Toque: escolhe o alvo (mais perto de você ou do centro da tela)
--   e trava nele. Toque de novo para soltar.
-- * Modo Camera: a câmera mira no alvo (com Camera Height).
--   Modo Stick: o seu personagem gruda atrás do alvo.
-- * "Lock Button Position" trava o botão no lugar.
-- * Nenhum clique ou tecla virtual é enviado.
local Lock = {
    Mode       = "Camera",   -- Camera | Stick
    Select     = "Nearest",  -- Nearest | Closest To Center
    Part       = "Head",     -- Head | Body
    MaxDist    = 200,
    Smooth     = 0,          -- 0 = trava seco | 0.9 = bem suave
    StickDist  = 4,          -- distância atrás do alvo no modo Stick
    PosLocked  = false,      -- trava de posição do botão
    BtnSize    = 80,
    CamHeight  = 5,          -- sobe a câmera (studs) enquanto trava
    ShowDot    = true,       -- ponto em cima do alvo (estilo GTA)
    DotSize    = 4,          -- ponto bem pequeno (px)
    Target     = nil,
    Gui        = nil,
    Button     = nil,
    Stroke     = nil,
    Dot        = nil,
    Label      = nil,
    Scale      = nil,
    Parts      = {},
    PosX       = 0,
    PosY       = 0,
}

local LOCK_POS_FILE  = "Buk/LockButton.txt"
local LOCK_STEP_NAME = "Buk_LockOn"

-- Parte do alvo que a câmera mira
local function lockPartOf(char)
    if Lock.Part == "Head" then
        return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

-- Jogador vivo e com a parte necessária? Retorna humanoid e parte
local function lockAlive(plr)
    local char = plr.Character
    if not char then
        return nil, nil
    end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local part = lockPartOf(char)
    if not hum or hum.Health <= 0 or not part then
        return nil, nil
    end
    return hum, part
end

local function pickLockTarget()
    local _, root = getRig()
    if not root then
        return nil
    end

    local cam = Workspace.CurrentCamera
    local best, bestScore = nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local hum, part = lockAlive(plr)
            if hum then
                local dist = (part.Position - root.Position).Magnitude
                if dist <= Lock.MaxDist then
                    local score = dist
                    if Lock.Select == "Closest To Center" then
                        score = nil
                        if cam then
                            local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                            if onScreen then
                                local vs = cam.ViewportSize
                                local dx, dy = sp.X - vs.X / 2, sp.Y - vs.Y / 2
                                score = math.sqrt(dx * dx + dy * dy)
                            end
                        end
                    end
                    if score and score < bestScore then
                        best, bestScore = plr, score
                    end
                end
            end
        end
    end

    return best
end

--------------------------------------------------------------------
-- Visual do botão
--------------------------------------------------------------------
-- Cores do botão: parado (branco) e travado (verde)
local LOCK_IDLE_ACCENT = Color3.fromRGB(255, 255, 255)
local LOCK_IDLE_BG     = Color3.fromRGB(14, 14, 18)
local LOCK_ON_ACCENT   = Color3.fromRGB(80, 255, 120)
local LOCK_ON_BG       = Color3.fromRGB(8, 28, 14)

local function tweenProps(obj, props, time)
    local ok = pcall(function()
        TweenService:Create(
            obj,
            TweenInfo.new(time or 0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            props
        ):Play()
    end)
    if not ok then
        for key, value in pairs(props) do
            pcall(function()
                obj[key] = value
            end)
        end
    end
end

local function updateLockButton()
    local btn = Lock.Button
    if not btn then
        return
    end

    local locked = Lock.Target ~= nil
    local accent = locked and LOCK_ON_ACCENT or LOCK_IDLE_ACCENT

    if Lock.Label then
        if locked then
            local name = tostring(Lock.Target.DisplayName or Lock.Target.Name)
            Lock.Label.Text = string.sub(name, 1, 9)
        else
            Lock.Label.Text = "LOCK ON"
        end
        tweenProps(Lock.Label, { TextColor3 = accent })
    end

    tweenProps(btn, { BackgroundColor3 = locked and LOCK_ON_BG or LOCK_IDLE_BG })

    if Lock.Stroke then
        tweenProps(Lock.Stroke, { Color = accent, Transparency = locked and 0 or 0.45 })
    end

    for _, part in ipairs(Lock.Parts) do
        if part:IsA("UIStroke") then
            tweenProps(part, { Color = accent })
        else
            tweenProps(part, { BackgroundColor3 = accent })
        end
    end
end

local function resizeLockDot(size)
    Lock.DotSize = size
    if Lock.Dot then
        Lock.Dot.Size = UDim2.fromOffset(size, size)
    end
end

local function hideLockDot()
    if Lock.Dot then
        Lock.Dot.Visible = false
    end
end

-- Põe o ponto na posição do alvo na tela
local function updateLockDot(part)
    local dot = Lock.Dot
    if not dot then
        return
    end
    local cam = Workspace.CurrentCamera
    if not Lock.ShowDot or not cam then
        dot.Visible = false
        return
    end
    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
    if onScreen then
        dot.Position = UDim2.fromOffset(sp.X, sp.Y)
        dot.Visible  = true
    else
        dot.Visible = false
    end
end

local function releaseLock()
    Lock.Target = nil
    hideLockDot()
    updateLockButton()
end

local function toggleLock()
    if Lock.Target then
        releaseLock()
        return
    end

    local plr = pickLockTarget()
    if not plr then
        notify("Nenhum jogador por perto.", "x", 2)
        return
    end

    Lock.Target = plr
    updateLockButton()
end

--------------------------------------------------------------------
-- Posição do botão (arrastar + salvar)
--------------------------------------------------------------------
local function clampLockPos(x, y)
    local size = Lock.Gui and Lock.Gui.AbsoluteSize or Vector2.new(1280, 720)
    local s = Lock.BtnSize
    return clamp(x, 0, max(size.X - s, 0)), clamp(y, 0, max(size.Y - s, 0))
end

local function setLockPos(x, y)
    x, y = clampLockPos(x, y)
    Lock.PosX, Lock.PosY = x, y
    if Lock.Button then
        -- (x, y) é o canto de cima à esquerda; o botão usa o centro como âncora
        local half = Lock.BtnSize / 2
        Lock.Button.Position = UDim2.fromOffset(x + half, y + half)
    end
end

local function saveLockPos()
    if type(writefile) ~= "function" then
        return
    end
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("Buk") then
            makefolder("Buk")
        end
        writefile(LOCK_POS_FILE, string.format("%d,%d", floor(Lock.PosX + 0.5), floor(Lock.PosY + 0.5)))
    end)
end

local function loadLockPos()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return nil, nil
    end
    local ok, text = pcall(function()
        if isfile(LOCK_POS_FILE) then
            return readfile(LOCK_POS_FILE)
        end
        return nil
    end)
    if ok and type(text) == "string" then
        local x, y = string.match(text, "^%s*(-?%d+)%s*,%s*(-?%d+)")
        if x and y then
            return tonumber(x), tonumber(y)
        end
    end
    return nil, nil
end

-- Coloca o ScreenGui onde o jogo não enxerga (ou no PlayerGui como plano B)
local function mountLockGui(gui)
    if type(gethui) == "function" then
        local ok, holder = pcall(gethui)
        if ok and holder then
            local placed = pcall(function()
                gui.Parent = holder
            end)
            if placed and gui.Parent then
                return true
            end
        end
    end

    local okCore = pcall(function()
        gui.Parent = game:GetService("CoreGui")
    end)
    if okCore and gui.Parent then
        return true
    end

    local okPlayer = pcall(function()
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 5)
    end)
    return okPlayer and gui.Parent ~= nil
end

local function buildLockButton()
    local gui = Instance.new("ScreenGui")
    gui.Name           = "BukLockOn"
    gui.ResetOnSpawn   = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder   = 999
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    if not mountLockGui(gui) then
        warnOnce("Lock On", "não consegui criar o botão na tela")
        pcall(function()
            gui:Destroy()
        end)
        return
    end
    Lock.Gui   = gui
    Lock.Parts = {}

    -- Botão: quadrado arredondado escuro. A borda muda de cor ao travar.
    -- (âncora no centro: o "clique" encolhe a partir do meio)
    local btn = Instance.new("TextButton")
    btn.Name                   = "Lock"
    btn.AutoButtonColor        = false
    btn.AnchorPoint            = Vector2.new(0.5, 0.5)
    btn.Size                   = UDim2.fromOffset(Lock.BtnSize, Lock.BtnSize)
    btn.BackgroundColor3       = LOCK_IDLE_BG
    btn.BackgroundTransparency = 0.15
    btn.BorderSizePixel        = 0
    btn.Text                   = ""
    btn.Parent                 = gui
    Lock.Button = btn

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.28, 0)
    corner.Parent = btn

    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Thickness       = 2
    stroke.Transparency    = 0.45
    stroke.Color           = LOCK_IDLE_ACCENT
    stroke.Parent          = btn
    Lock.Stroke = stroke

    -- leve degradê (mais claro em cima, mais escuro embaixo)
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color    = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(175, 175, 185))
    gradient.Parent   = btn

    -- efeito de clique
    local scale = Instance.new("UIScale")
    scale.Scale  = 1
    scale.Parent = btn
    Lock.Scale   = scale

    -- Ícone de mira: círculo + 4 traços + ponto no meio
    local icon = Instance.new("Frame")
    icon.Name                   = "Icon"
    icon.BackgroundTransparency = 1
    icon.AnchorPoint            = Vector2.new(0.5, 0.5)
    icon.Position               = UDim2.fromScale(0.5, 0.38)
    icon.Size                   = UDim2.fromScale(0.5, 0.5)
    icon.Parent                 = btn

    local ring = Instance.new("Frame")
    ring.Name                   = "Ring"
    ring.BackgroundTransparency = 1
    ring.AnchorPoint            = Vector2.new(0.5, 0.5)
    ring.Position               = UDim2.fromScale(0.5, 0.5)
    ring.Size                   = UDim2.fromScale(0.62, 0.62)
    ring.Parent                 = icon

    local ringCorner = Instance.new("UICorner")
    ringCorner.CornerRadius = UDim.new(1, 0)
    ringCorner.Parent       = ring

    local ringStroke = Instance.new("UIStroke")
    ringStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    ringStroke.Thickness       = 2
    ringStroke.Color           = LOCK_IDLE_ACCENT
    ringStroke.Parent          = ring
    table.insert(Lock.Parts, ringStroke)

    local function addTick(ax, ay, sx, ox, sy, oy)
        local tick = Instance.new("Frame")
        tick.BorderSizePixel  = 0
        tick.BackgroundColor3 = LOCK_IDLE_ACCENT
        tick.AnchorPoint      = Vector2.new(ax, ay)
        tick.Position         = UDim2.fromScale(ax, ay)
        tick.Size             = UDim2.new(sx, ox, sy, oy)
        tick.Parent           = icon
        table.insert(Lock.Parts, tick)
    end
    addTick(0.5, 0,   0,    2, 0.26, 0) -- cima
    addTick(0.5, 1,   0,    2, 0.26, 0) -- baixo
    addTick(0,   0.5, 0.26, 0, 0,    2) -- esquerda
    addTick(1,   0.5, 0.26, 0, 0,    2) -- direita

    local center = Instance.new("Frame")
    center.BorderSizePixel  = 0
    center.BackgroundColor3 = LOCK_IDLE_ACCENT
    center.AnchorPoint      = Vector2.new(0.5, 0.5)
    center.Position         = UDim2.fromScale(0.5, 0.5)
    center.Size             = UDim2.fromOffset(4, 4)
    center.Parent           = icon

    local centerCorner = Instance.new("UICorner")
    centerCorner.CornerRadius = UDim.new(1, 0)
    centerCorner.Parent       = center
    table.insert(Lock.Parts, center)

    -- Texto embaixo: "LOCK ON" ou o nome do alvo travado
    local label = Instance.new("TextLabel")
    label.Name                   = "Label"
    label.BackgroundTransparency = 1
    label.AnchorPoint            = Vector2.new(0.5, 0.5)
    label.Position               = UDim2.fromScale(0.5, 0.82)
    label.Size                   = UDim2.fromScale(0.86, 0.2)
    label.Font                   = Enum.Font.GothamBold
    label.Text                   = "LOCK ON"
    label.TextColor3             = LOCK_IDLE_ACCENT
    label.TextScaled             = true
    label.Parent                 = btn
    Lock.Label = label

    local limit = Instance.new("UITextSizeConstraint")
    limit.MinTextSize = 6
    limit.MaxTextSize = 14
    limit.Parent      = label

    -- Ponto do lock: só uma bolinha branca, sem contorno
    local dot = Instance.new("Frame")
    dot.Name                   = "LockDot"
    dot.AnchorPoint            = Vector2.new(0.5, 0.5)
    dot.Size                   = UDim2.fromOffset(Lock.DotSize, Lock.DotSize)
    dot.Position               = UDim2.fromOffset(0, 0)
    dot.BackgroundColor3       = Color3.fromRGB(255, 255, 255)
    dot.BackgroundTransparency = 0
    dot.BorderSizePixel        = 0
    dot.Active                 = false
    dot.Visible                = false
    dot.ZIndex                 = 5
    dot.Parent                 = gui
    Lock.Dot = dot

    local dotCorner = Instance.new("UICorner")
    dotCorner.CornerRadius = UDim.new(1, 0)
    dotCorner.Parent       = dot

    -- posição inicial: a salva, ou o meio da direita da tela
    local sx, sy = loadLockPos()
    if sx and sy then
        setLockPos(sx, sy)
    else
        local size = gui.AbsoluteSize
        setLockPos(size.X - Lock.BtnSize - 24, size.Y * 0.45)
    end

    -- Toque: abre/solta o lock. Arrastar: move o botão (se não estiver travado)
    local pressInput, pressStart, btnStartX, btnStartY, dragged = nil, nil, 0, 0, false

    connect(btn.InputBegan, function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
            pressInput = input
            pressStart = input.Position
            btnStartX, btnStartY = Lock.PosX, Lock.PosY
            dragged = false
            tweenProps(scale, { Scale = 0.92 }, 0.08)
        end
    end)

    connect(UserInputService.InputChanged, function(input)
        if not pressInput then
            return
        end
        local t = input.UserInputType
        if input ~= pressInput and t ~= Enum.UserInputType.MouseMovement then
            return
        end

        local dx = input.Position.X - pressStart.X
        local dy = input.Position.Y - pressStart.Y
        if math.abs(dx) + math.abs(dy) > 12 then
            dragged = true
        end
        if dragged and not Lock.PosLocked then
            setLockPos(btnStartX + dx, btnStartY + dy)
        end
    end)

    connect(UserInputService.InputEnded, function(input)
        if not pressInput then
            return
        end
        local sameMouse = pressInput.UserInputType == Enum.UserInputType.MouseButton1
            and input.UserInputType == Enum.UserInputType.MouseButton1
        if input ~= pressInput and not sameMouse then
            return
        end

        pressInput = nil
        tweenProps(scale, { Scale = 1 }, 0.12)
        if dragged then
            if not Lock.PosLocked then
                saveLockPos()
            end
        else
            toggleLock()
        end
        dragged = false
    end)

    updateLockButton()
end

local function resizeLockButton(size)
    Lock.BtnSize = size
    if Lock.Button then
        Lock.Button.Size = UDim2.fromOffset(size, size)
        setLockPos(Lock.PosX, Lock.PosY) -- mantém dentro da tela
    end
end

--------------------------------------------------------------------
-- Loop do lock
--------------------------------------------------------------------
local function lockStep()
    local plr = Lock.Target
    if not plr then
        return
    end

    local hum, part = lockAlive(plr)
    local myHum, root = getRig()

    -- alvo morreu/saiu ou você morreu: solta
    if not hum or not myHum or not root or myHum.Health <= 0 then
        releaseLock()
        return
    end

    if (part.Position - root.Position).Magnitude > Lock.MaxDist * 1.5 then
        releaseLock()
        return
    end

    local cam = Workspace.CurrentCamera

    if Lock.Mode == "Stick" then
        local theirRoot = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if theirRoot then
            root.CFrame = theirRoot.CFrame * CFrame.new(0, 0, Lock.StickDist)
            root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        end
    elseif cam then
        -- sobe a câmera e continua olhando para o alvo
        local from  = cam.CFrame.Position + Vector3.new(0, Lock.CamHeight, 0)
        local goal  = CFrame.new(from, part.Position)
        local alpha = 1 - Lock.Smooth
        if alpha >= 1 then
            cam.CFrame = goal
        else
            cam.CFrame = cam.CFrame:Lerp(goal, alpha)
        end
    end

    updateLockDot(part)
end

-- Depois da câmera padrão do Roblox, para a nossa mira valer
RunService:BindToRenderStep(LOCK_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function()
    local ok, err = pcall(lockStep)
    if not ok then
        warnOnce("Lock On", err)
    end
end)

buildLockButton()

--------------------------------------------------------------------
-- Unload (limpa tudo e fecha a janela)
--------------------------------------------------------------------
local function Cleanup()
    Ready = false

    -- desliga tudo e devolve os valores originais do jogo
    State.WalkSpeedOn  = false
    State.InfiniteJump = false
    State.PunchJump    = false
    Punch.Calibrating  = false
    Hook.On            = false
    pcall(restoreSpeed)
    pcall(setFullbright, false)
    pcall(setFov, false)
    disconnectOrig()

    ESP.Name, ESP.Health, ESP.Tracer, ESP.Box = false, false, false, false

    for _, conn in ipairs(Connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    table.clear(Connections)

    clearESP()

    Lock.Target = nil
    pcall(function()
        RunService:UnbindFromRenderStep(LOCK_STEP_NAME)
    end)
    if Lock.Gui then
        pcall(function()
            Lock.Gui:Destroy()
        end)
        Lock.Gui, Lock.Button, Lock.Stroke, Lock.Dot = nil, nil, nil, nil
        Lock.Label, Lock.Scale, Lock.Parts = nil, nil, {}
    end

    env.Buk_Unload = nil
end

local function Unload()
    if Unloaded then
        return
    end

    -- Salva antes de fechar (a janela ainda existe, então é seguro)
    if Config and Ready then
        pcall(function()
            Config:Save()
        end)
    end

    Unloaded = true
    Cleanup()
    pcall(function()
        Window:Destroy()
    end)
end

env.Buk_Unload = Unload

-- Se o usuário fechar a janela pelo botão X, também limpa tudo
pcall(function()
    Window:OnDestroy(function()
        if not Unloaded then
            Unloaded = true
            Cleanup()
        end
    end)
end)

local function confirmUnload()
    local ok = pcall(function()
        Window:Dialog({
            Title   = "Unload Script",
            Content = "Isso remove o Buk, desliga tudo e fecha a janela. Deseja continuar?",
            Buttons = {
                {
                    Title    = "Cancelar",
                    Variant  = "Secondary",
                    Callback = function() end,
                },
                {
                    Title    = "Unload",
                    Variant  = "Primary",
                    Callback = function()
                        Unload()
                    end,
                },
            },
        })
    end)
    if not ok then
        Unload()
    end
end

--------------------------------------------------------------------
-- Interface
--------------------------------------------------------------------
local function newSection(tab, title, icon)
    return tab:Section({
        Title     = title,
        Icon      = icon,
        Box       = true,
        BoxBorder = true,
        Opened    = true,
    })
end

-- Os dropdowns podem devolver texto ou tabela
local function optionText(option)
    if type(option) == "table" then
        option = option.Title or option[1]
    end
    return type(option) == "string" and option or nil
end

-- Aba 1: Player ----------------------------------------------------
local PlayerTab = Window:Tab({
    Title = "Player",
    Icon  = "user",
})

local SpeedSection = newSection(PlayerTab, "Speed", "gauge")

SpeedSection:Toggle({
    Title = "WalkSpeed",
    Desc  = "WalkSpeed de verdade: o jogo não consegue resetar a velocidade (volta ao normal ao desligar)",
    Flag  = "Player_WalkSpeedOn",
    Value = false,
    Callback = function(state)
        setWalkSpeed(state)
        queueSave()
    end,
})

SpeedSection:Slider({
    Title = "Speed",
    Desc  = "Velocidade de andar (o normal do Roblox é 16)",
    Flag  = "Player_WalkSpeed",
    Step  = 1,
    Value = { Min = 1, Max = 120, Default = 32 },
    Callback = function(value)
        State.WalkSpeed = clamp(value, 1, 120) -- config antiga com valor maior é cortada
        queueSave()
    end,
})

local JumpSection = newSection(PlayerTab, "Jump", "chevrons-up")

JumpSection:Toggle({
    Title = "Infinite Jump",
    Desc  = "Pule infinitamente no ar",
    Flag  = "Player_InfiniteJump",
    Value = false,
    Callback = function(state)
        State.InfiniteJump = state
        queueSave()
    end,
})

local PunchSection = newSection(PlayerTab, "Punch Jump", "zap")

PunchSection:Toggle({
    Title = "Punch Jump",
    Desc  = "Depois de alguns socos seguidos (M1) o personagem pula sozinho, igual ao TSB",
    Flag  = "Player_PunchJump",
    Value = true,
    Callback = function(state)
        State.PunchJump = state
        Punch.Count     = 0
        queueSave()
    end,
})

PunchSection:Slider({
    Title = "Punches",
    Desc  = "Quantos socos seguidos até pular (padrão: 3)",
    Flag  = "Player_PunchCount",
    Step  = 1,
    Value = { Min = 2, Max = 6, Default = 3 },
    Callback = function(value)
        Punch.Needed = clamp(floor(value), 2, 6)
        queueSave()
    end,
})

PunchSection:Slider({
    Title = "Combo Time (ms)",
    Desc  = "Tempo máximo entre um soco e o outro. Passou disso, a contagem zera (recomendado: 600)",
    Flag  = "Player_PunchWindow600", -- flag nova: ignora o 1000 antigo salvo
    Step  = 50,
    Value = { Min = 200, Max = 2000, Default = 600 },
    Callback = function(value)
        Punch.Window = clamp(value, 200, 2000) / 1000
        queueSave()
    end,
})

PunchSection:Toggle({
    Title = "Reset On Other Moves",
    Desc  = "Se você usar outro golpe no meio (skill, dash, bloqueio), a contagem de socos zera na hora",
    Flag  = "Player_PunchResetOnMove",
    Value = true,
    Callback = function(state)
        Punch.ResetOnMove = state
        Punch.Count       = 0
        queueSave()
    end,
})

PunchSection:Button({
    Title = "Set M1 Button (Mobile)",
    Desc  = "No celular: aperte, feche o menu e toque no botão de soco do jogo (só precisa fazer uma vez)",
    Icon  = "mouse-pointer-click",
    Callback = function()
        startPunchCalibration()
    end,
})

-- Aba 2: Visual ----------------------------------------------------
local VisualTab = Window:Tab({
    Title = "Visual",
    Icon  = "eye",
})

local FeaturesSection = newSection(VisualTab, "ESP", "scan-eye")

FeaturesSection:Toggle({
    Title = "Esp Name",
    Desc  = "Mostra o nome dos jogadores",
    Flag  = "Esp_Name",
    Value = false,
    Callback = function(state)
        setESP("Name", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Health",
    Desc  = "Mostra a barra de vida dos jogadores",
    Flag  = "Esp_Health",
    Value = false,
    Callback = function(state)
        setESP("Health", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Line Bottom",
    Desc  = "Linha do centro inferior da tela até cada jogador",
    Flag  = "Esp_LineBottom",
    Value = false,
    Callback = function(state)
        setESP("Tracer", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Box Corner",
    Desc  = "Caixa em cantos ao redor dos jogadores",
    Flag  = "Esp_BoxCorner",
    Value = false,
    Callback = function(state)
        setESP("Box", state)
        queueSave()
    end,
})

local OptionsSection = newSection(VisualTab, "ESP Options", "sliders-horizontal")

OptionsSection:Toggle({
    Title = "Team Check",
    Desc  = "Esconde os jogadores do seu time",
    Flag  = "Esp_TeamCheck",
    Value = false,
    Callback = function(state)
        ESP.TeamCheck = state
        queueSave()
    end,
})

OptionsSection:Toggle({
    Title = "Show Distance",
    Desc  = "Mostra a distância ao lado do nome",
    Flag  = "Esp_ShowDistance",
    Value = true,
    Callback = function(state)
        ESP.ShowDistance = state
        queueSave()
    end,
})

OptionsSection:Slider({
    Title = "Max Distance",
    Desc  = "Distância máxima para mostrar o ESP (studs)",
    Flag  = "Esp_MaxDistance",
    Step  = 50,
    Value = { Min = 100, Max = 5000, Default = 5000 },
    Callback = function(value)
        ESP.MaxDistance = value
        queueSave()
    end,
})

OptionsSection:Colorpicker({
    Title   = "Esp Color",
    Desc    = "Cor da caixa e da linha",
    Flag    = "Esp_Color",
    Default = Color3.fromRGB(255, 70, 70),
    Callback = function(color)
        ESP.Color = color
        applyESPColor()
        queueSave()
    end,
})

local WorldSection = newSection(VisualTab, "World", "sun")

WorldSection:Toggle({
    Title = "Fullbright",
    Desc  = "Tira a escuridão e a neblina do mapa",
    Flag  = "World_Fullbright",
    Value = false,
    Callback = function(state)
        setFullbright(state)
        queueSave()
    end,
})

WorldSection:Toggle({
    Title = "Custom FOV",
    Desc  = "Muda o campo de visão da câmera (volta ao normal quando desligar)",
    Flag  = "World_FovOn",
    Value = false,
    Callback = function(state)
        setFov(state)
        queueSave()
    end,
})

WorldSection:Slider({
    Title = "FOV",
    Desc  = "Campo de visão (o normal é 70)",
    Flag  = "World_Fov",
    Step  = 1,
    Value = { Min = 40, Max = 120, Default = 70 },
    Callback = function(value)
        State.Fov = value
        queueSave()
    end,
})

-- Aba 3: Lock On ---------------------------------------------------
local LockTab = Window:Tab({
    Title = "Lock On",
    Icon  = "crosshair",
})

local ButtonSection = newSection(LockTab, "Button", "mouse-pointer-click")

ButtonSection:Toggle({
    Title = "Show Button",
    Desc  = "Mostra o botão LOCK ON na tela (toque para travar/soltar)",
    Flag  = "Lock_ShowButton",
    Value = true,
    Callback = function(state)
        if Lock.Gui then
            Lock.Gui.Enabled = state
        end
        if not state then
            releaseLock()
        end
        queueSave()
    end,
})

ButtonSection:Toggle({
    Title = "Lock Button Position",
    Desc  = "Trava o botão no lugar: ele não sai mais arrastando, só responde ao toque",
    Flag  = "Lock_PosLocked",
    Value = false,
    Callback = function(state)
        Lock.PosLocked = state
        queueSave()
    end,
})

ButtonSection:Slider({
    Title = "Button Size",
    Desc  = "Tamanho do botão na tela",
    Flag  = "Lock_ButtonSize",
    Step  = 5,
    Value = { Min = 60, Max = 140, Default = 80 },
    Callback = function(value)
        resizeLockButton(clamp(value, 60, 140))
        queueSave()
    end,
})

local CameraSection = newSection(LockTab, "Camera", "camera")

CameraSection:Slider({
    Title = "Camera Height",
    Desc  = "Sobe a câmera enquanto o lock está ligado (studs). 0 = câmera normal",
    Flag  = "Lock_CameraHeight",
    Step  = 1,
    Value = { Min = 0, Max = 40, Default = 5 },
    Callback = function(value)
        Lock.CamHeight = value
        queueSave()
    end,
})

CameraSection:Slider({
    Title = "Smoothness",
    Desc  = "0 = trava seco. Quanto maior, mais suave a câmera acompanha (modo Camera)",
    Flag  = "Lock_Smoothness",
    Step  = 5,
    Value = { Min = 0, Max = 90, Default = 0 },
    Callback = function(value)
        Lock.Smooth = value / 100
        queueSave()
    end,
})

CameraSection:Toggle({
    Title = "Show Dot",
    Desc  = "Mostra um pontinho branco em cima do alvo travado",
    Flag  = "Lock_ShowDot",
    Value = true,
    Callback = function(state)
        Lock.ShowDot = state
        if not state then
            hideLockDot()
        end
        queueSave()
    end,
})

CameraSection:Slider({
    Title = "Dot Size",
    Desc  = "Tamanho do ponto em pixels (menor = mais discreto)",
    Flag  = "Lock_DotPx",
    Step  = 1,
    Value = { Min = 2, Max = 12, Default = 4 },
    Callback = function(value)
        resizeLockDot(value)
        queueSave()
    end,
})

local TargetSection = newSection(LockTab, "Target", "target")

TargetSection:Dropdown({
    Title  = "Lock Mode",
    Desc   = "Camera: a câmera trava no player. Stick: seu personagem gruda atrás dele",
    Flag   = "Lock_Mode",
    Values = { "Camera", "Stick" },
    Value  = "Camera",
    Callback = function(option)
        local text = optionText(option)
        if text then
            Lock.Mode = text
        end
        queueSave()
    end,
})

TargetSection:Dropdown({
    Title  = "Select By",
    Desc   = "Nearest: o mais perto de você. Closest To Center: o mais perto do centro da tela",
    Flag   = "Lock_SelectBy",
    Values = { "Nearest", "Closest To Center" },
    Value  = "Nearest",
    Callback = function(option)
        local text = optionText(option)
        if text then
            Lock.Select = text
        end
        queueSave()
    end,
})

TargetSection:Dropdown({
    Title  = "Target Part",
    Desc   = "Parte do corpo que a câmera mira",
    Flag   = "Lock_TargetPart",
    Values = { "Head", "Body" },
    Value  = "Head",
    Callback = function(option)
        local text = optionText(option)
        if text then
            Lock.Part = text
        end
        queueSave()
    end,
})

TargetSection:Slider({
    Title = "Max Distance",
    Desc  = "Só trava em quem estiver até essa distância (studs)",
    Flag  = "Lock_MaxDistance",
    Step  = 10,
    Value = { Min = 20, Max = 500, Default = 200 },
    Callback = function(value)
        Lock.MaxDist = value
        queueSave()
    end,
})

TargetSection:Slider({
    Title = "Stick Distance",
    Desc  = "Distância atrás do alvo no modo Stick (studs)",
    Flag  = "Lock_StickDistance",
    Step  = 1,
    Value = { Min = 2, Max = 15, Default = 4 },
    Callback = function(value)
        Lock.StickDist = value
        queueSave()
    end,
})

-- Aba 4: Settings --------------------------------------------------
local SettingsTab = Window:Tab({
    Title = "Settings",
    Icon  = "settings",
})

local InterfaceSection = newSection(SettingsTab, "Interface", "palette")

InterfaceSection:Toggle({
    Title = "Transparent",
    Desc  = "Deixa o fundo da janela semitransparente",
    Flag  = "Theme_Transparent",
    Value = true,
    Callback = function(state)
        pcall(function()
            Window:ToggleTransparency(state)
        end)
        queueSave()
    end,
})

local MenuKeybind = InterfaceSection:Keybind({
    Title = "Menu Key",
    Desc  = "Tecla para abrir e fechar a janela",
    Flag  = "UI_MenuKey",
    Value = "RightShift",
    Callback = function(key)
        applyMenuKey(key)
        queueSave()
    end,
})

local ConfigSection = newSection(SettingsTab, "Configuration", "save")

ConfigSection:Button({
    Title = "Save Settings",
    Desc  = "Salva todas as opções atuais (também salva sozinho)",
    Icon  = "save",
    Callback = function()
        if not Config then
            notify("Não foi possível salvar: seu executor não suporta writefile.", "x", 4)
            return
        end

        local ok, result = pcall(function()
            return Config:Save()
        end)

        if ok and result then
            notify("Configurações salvas com sucesso!", "check", 3)
        else
            notify("Falha ao salvar as configurações.", "x", 4)
        end
    end,
})

ConfigSection:Button({
    Title = "Rejoin Server",
    Desc  = "Reentra no mesmo servidor",
    Icon  = "refresh-cw",
    Callback = function()
        pcall(function()
            game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
        end)
    end,
})

ConfigSection:Button({
    Title = "Unload Script",
    Desc  = "Remove o script, desliga tudo e fecha a janela",
    Icon  = "trash-2",
    Callback = function()
        confirmUnload()
    end,
})

--------------------------------------------------------------------
-- Config: registra os elementos com Flag e carrega o que foi salvo
-- (criado por último, depois que todos os elementos já existem)
--------------------------------------------------------------------
if Window.ConfigManager then
    local ok, cfg = pcall(function()
        return Window.ConfigManager:CreateConfig("Buk", true)
    end)

    if ok and cfg then
        Config = cfg
        pcall(function()
            Config:Load()
        end)
    end
end

-- A partir daqui, qualquer mudança dispara o auto-save
Ready = true

-- Garante que a tecla do menu salva seja aplicada
pcall(function()
    local key = MenuKeybind and MenuKeybind.Value
    if key ~= nil then
        applyMenuKey(key)
    end
end)

-- Abre direto na aba Player
pcall(function()
    PlayerTab:Select()
end)

notify("Buk v" .. VERSION .. " carregado! Abra/feche o menu com a Menu Key (padrão: RightShift).", "check", 4)
