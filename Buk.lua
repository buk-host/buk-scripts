--[[
    TSB BU  |  by Nobody  |  v4.0
    UI  : WindUI
    Abas: Player | Settings
    Menu: RightShift (pode ser trocado em Settings > Menu Key)

    v4.0: script renomeado para TSB BU e enxugado: ficaram só as funções
    de Player pensadas para o TSB.
      - Removidos: ESP, WalkSpeed, Infinite Jump, Fullbright, FOV,
        Transparent, Save Settings (já salva sozinho) e as opções extras
        do Lock On (agora ele usa os valores recomendados)
      - Punch Jump refeito: pula mesmo quando o jogo bloqueia o pulo
        durante o soco, aceita um "tiquinho" no ar e acerta o botão M1
        no celular mesmo com a tela com barra no topo
      - Lock On: novo "Face Target" (o personagem vira para o alvo, assim
        o soco vai na direção certa)
]]

local VERSION = "4.0"

--------------------------------------------------------------------
-- Evita rodar duas vezes: descarrega a versão anterior primeiro
--------------------------------------------------------------------
local env = (getgenv and getgenv()) or _G
local hadOld = false
for _, key in ipairs({ "TSBBU_Unload", "Buk_Unload" }) do -- "Buk_Unload" = versões antigas
    if env[key] then
        pcall(env[key])
        env[key] = nil
        hadOld = true
    end
end
if hadOld then
    task.wait(0.6)
end

--------------------------------------------------------------------
-- Serviços
--------------------------------------------------------------------
local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace        = game:GetService("Workspace")
local TweenService     = game:GetService("TweenService")
local GuiService       = game:GetService("GuiService")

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
    warn("[TSB BU] Não foi possível carregar a WindUI.")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title    = "TSB BU",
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
    Title         = "TSB BU",
    Author        = "by Nobody",
    Icon          = "box",
    Folder        = "TSB_BU", -- pasta usada para salvar as configurações
    Theme         = "Darker",
    Transparent   = true,
    Size          = isMobile and UDim2.fromOffset(560, 340) or UDim2.fromOffset(580, 460),
    SideBarWidth  = isMobile and 150 or 180,
    HideSearchBar = true,
    ToggleKey     = Enum.KeyCode.RightShift,
    OpenButton    = {
        Title     = "TSB BU",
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
    warn("[TSB BU] Já existe uma janela WindUI aberta.")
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
            Title    = "TSB BU",
            Content  = content,
            Icon     = icon or "info",
            Duration = duration or 3,
        })
    end)
end

local function warnOnce(tag, err)
    if not Warned[tag] then
        Warned[tag] = true
        warn("[TSB BU] " .. tag .. ": " .. tostring(err))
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
    PunchJump = true,
}

--------------------------------------------------------------------
-- Punch Jump: depois de X socos (M1) seguidos o personagem pula
--------------------------------------------------------------------
local PUNCH_BTN_FILE   = "TSB_BU/PunchButton.txt"
local PUNCH_BTN_LEGACY = "Buk/PunchButton.txt" -- versões antigas

local Punch = {
    Count       = 0,
    LastHit     = 0,
    LastJump    = 0,
    LastGround  = 0,
    Needed      = 3,     -- quantos socos até pular
    Window      = 0.7,   -- segundos máximos entre um soco e o outro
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
        if isfile(PUNCH_BTN_LEGACY) then
            return readfile(PUNCH_BTN_LEGACY)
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
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("TSB_BU") then
            makefolder("TSB_BU")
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

-- Objetos de tela no ponto tocado. Testa o ponto normal e também o ponto
-- somado à barra de cima do Roblox: botões de ScreenGui com IgnoreGuiInset
-- ficam "deslocados" e antes eram perdidos (era uma causa de o pulo falhar).
local function guiHitsAt(position)
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then
        return {}, nil
    end

    local inset = Vector2.new(0, 0)
    pcall(function()
        inset = GuiService:GetGuiInset()
    end)

    local hits, seen = {}, {}
    local function collect(x, y)
        local ok, list = pcall(function()
            return pg:GetGuiObjectsAtPosition(x, y)
        end)
        if ok and list then
            for _, obj in ipairs(list) do
                if not seen[obj] then
                    seen[obj] = true
                    hits[#hits + 1] = obj
                end
            end
        end
    end

    collect(position.X, position.Y)
    if inset.Y > 0 then
        collect(position.X, position.Y + inset.Y)
    end
    return hits, pg
end

local function isOurs(obj)
    return obj:FindFirstAncestor("TouchGui") ~= nil -- joystick e botão de pulo do Roblox
        or obj:FindFirstAncestor("TSBBU_LockOn") ~= nil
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

-- Teclas que NÃO zeram a contagem (andar, correr, mexer câmera)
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

-- Velocidade de subida do pulo do jogo (se o jogo zerou, usa 50, o normal)
local function jumpSpeed(hum)
    local speed
    if hum.UseJumpPower then
        speed = hum.JumpPower
    else
        speed = math.sqrt(2 * Workspace.Gravity * hum.JumpHeight)
    end
    if speed ~= speed or speed < 20 then
        speed = 50
    end
    return speed
end

-- Guarda o último instante em que você estava no chão. Assim o pulo ainda
-- vale se o soco der um passinho e o pé sair do chão por uma fração de segundo.
loop(RunService.Heartbeat, "PunchGround", function()
    if not State.PunchJump then
        return
    end
    local hum = getRig()
    if hum and hum.FloorMaterial ~= Enum.Material.Air then
        Punch.LastGround = os.clock()
    end
end)

local function punchJump()
    local hum, root = getRig()
    if not hum or not root or hum.Health <= 0 then
        return
    end

    local now = os.clock()
    if now - Punch.LastJump < 0.3 then
        return
    end
    if hum.Sit or hum.PlatformStand or hum:GetState() == Enum.HumanoidStateType.Dead then
        return
    end
    -- só pula se estava no chão agora há pouco (não vira pulo duplo no ar)
    if now - Punch.LastGround > 0.15 then
        return
    end

    Punch.LastJump = now
    local speed = jumpSpeed(hum)

    -- 1) pulo normal (libera o estado de pulo caso o jogo tenha travado)
    pcall(function()
        hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
        hum.Jump = true
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end)

    -- 2) conferência: se em 0.06s você não subiu (o jogo bloqueou o pulo
    --    durante o soco), dá a subida direto na velocidade do personagem
    task.delay(0.06, function()
        if Unloaded then
            return
        end
        local h, r = getRig()
        if h ~= hum or not r or hum.Health <= 0 then
            return
        end
        local v = r.AssemblyLinearVelocity
        if v.Y >= speed * 0.4 then
            return -- o pulo normal funcionou
        end
        pcall(function()
            r.AssemblyLinearVelocity = Vector3.new(v.X, speed, v.Z)
            hum:ChangeState(Enum.HumanoidStateType.Freefall)
        end)
    end)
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
    FaceTarget = false,      -- o personagem vira para o alvo enquanto trava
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

local LOCK_POS_FILE   = "TSB_BU/LockButton.txt"
local LOCK_POS_LEGACY = "Buk/LockButton.txt" -- versões antigas
local LOCK_STEP_NAME  = "TSBBU_LockOn"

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
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("TSB_BU") then
            makefolder("TSB_BU")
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
        if isfile(LOCK_POS_LEGACY) then
            return readfile(LOCK_POS_LEGACY)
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
    gui.Name           = "TSBBU_LockOn"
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

    -- vira o personagem para o alvo (só no plano horizontal)
    if Lock.FaceTarget and Lock.Mode ~= "Stick" then
        local flat = Vector3.new(part.Position.X, root.Position.Y, part.Position.Z)
        if (flat - root.Position).Magnitude > 1 then
            root.CFrame = CFrame.lookAt(root.Position, flat)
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

    -- desliga tudo
    State.PunchJump   = false
    Punch.Calibrating = false

    for _, conn in ipairs(Connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    table.clear(Connections)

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

    env.TSBBU_Unload = nil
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

env.TSBBU_Unload = Unload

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
            Content = "Isso remove o TSB BU, desliga tudo e fecha a janela. Deseja continuar?",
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

-- Os dropdowns/abas ficam enxutos: só o que importa para o TSB
-- Aba 1: Player ----------------------------------------------------
local PlayerTab = Window:Tab({
    Title = "Player",
    Icon  = "user",
})

local PunchSection = newSection(PlayerTab, "Punch Jump", "zap")

PunchSection:Toggle({
    Title = "Punch Jump",
    Desc  = "Depois de alguns socos seguidos (M1) o personagem pula sozinho, igual ao TSB",
    Flag  = "PunchJump",
    Value = true,
    Callback = function(state)
        State.PunchJump = state
        Punch.Count     = 0
        queueSave()
    end,
})

PunchSection:Slider({
    Title = "Punches",
    Desc  = "Quantos socos seguidos até pular (recomendado: 3)",
    Flag  = "PunchCount",
    Step  = 1,
    Value = { Min = 2, Max = 6, Default = 3 },
    Callback = function(value)
        Punch.Needed = clamp(floor(value), 2, 6)
        queueSave()
    end,
})

PunchSection:Slider({
    Title = "Combo Time (ms)",
    Desc  = "Tempo máximo entre um soco e o outro. Passou disso, a contagem zera (recomendado: 700)",
    Flag  = "PunchWindow",
    Step  = 50,
    Value = { Min = 200, Max = 2000, Default = 700 },
    Callback = function(value)
        Punch.Window = clamp(value, 200, 2000) / 1000
        queueSave()
    end,
})

PunchSection:Toggle({
    Title = "Reset On Other Moves",
    Desc  = "Se você usar outro golpe no meio (skill, dash, bloqueio), a contagem de socos zera na hora",
    Flag  = "PunchResetOnMove",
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

local LockSection = newSection(PlayerTab, "Lock On", "crosshair")

LockSection:Toggle({
    Title = "Show Button",
    Desc  = "Mostra o botão LOCK ON na tela (toque para travar/soltar no player mais perto)",
    Flag  = "LockShowButton",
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

LockSection:Toggle({
    Title = "Lock Button Position",
    Desc  = "Trava o botão no lugar: ele não sai mais arrastando, só responde ao toque",
    Flag  = "LockPosLocked",
    Value = false,
    Callback = function(state)
        Lock.PosLocked = state
        queueSave()
    end,
})

LockSection:Slider({
    Title = "Button Size",
    Desc  = "Tamanho do botão na tela",
    Flag  = "LockButtonSize",
    Step  = 5,
    Value = { Min = 60, Max = 140, Default = 80 },
    Callback = function(value)
        resizeLockButton(clamp(value, 60, 140))
        queueSave()
    end,
})

LockSection:Toggle({
    Title = "Face Target",
    Desc  = "Enquanto o lock estiver ligado, o personagem vira para o alvo (o soco vai na direção dele)",
    Flag  = "LockFaceTarget",
    Value = false,
    Callback = function(state)
        Lock.FaceTarget = state
        queueSave()
    end,
})

-- Aba 2: Settings --------------------------------------------------
local SettingsTab = Window:Tab({
    Title = "Settings",
    Icon  = "settings",
})

local MenuSection = newSection(SettingsTab, "Menu", "palette")

local MenuKeybind = MenuSection:Keybind({
    Title = "Menu Key",
    Desc  = "Tecla para abrir e fechar a janela",
    Flag  = "MenuKey",
    Value = "RightShift",
    Callback = function(key)
        applyMenuKey(key)
        queueSave()
    end,
})

MenuSection:Button({
    Title = "Rejoin Server",
    Desc  = "Reentra no mesmo servidor",
    Icon  = "refresh-cw",
    Callback = function()
        pcall(function()
            game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
        end)
    end,
})

MenuSection:Button({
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
        return Window.ConfigManager:CreateConfig("TSB_BU", true)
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

notify("TSB BU v" .. VERSION .. " carregado! Abra/feche o menu com a Menu Key (padrão: RightShift).", "check", 4)
