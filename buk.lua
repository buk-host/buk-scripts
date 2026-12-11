--[[
    MVS Duels  |  v5.3
    Feito pra: Assassinos vs. Xerifes DUELS (Murderers VS Sheriffs DUELS)
    UI  : WindUI
    Abas: Main (WalkSpeed) | Aimbot (Aimbot + Lock On + Settings) | ESP
    Menu: botão flutuante "MVS Duels" (toque para abrir/fechar)
]]

local VERSION = "5.3"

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
    warn("[MVS Duels] Não foi possível carregar a WindUI.")
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title    = "MVS Duels",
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
    Title         = "MVS Duels",
    Author        = "by Nobody",
    Icon          = "box",
    Folder        = "TSB_BU", -- pasta usada para salvar as configurações
    Theme         = "Darker",
    Transparent   = true,
    Size          = isMobile and UDim2.fromOffset(560, 340) or UDim2.fromOffset(580, 460),
    SideBarWidth  = isMobile and 150 or 180,
    HideSearchBar = true,
    OpenButton    = {
        Title     = "MVS Duels",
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
    warn("[MVS Duels] Já existe uma janela WindUI aberta.")
    return
end

pcall(function()
    Window:Tag({
        Title  = "v" .. VERSION .. " FPS",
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
            Title    = "MVS Duels",
            Content  = content,
            Icon     = icon or "info",
            Duration = duration or 3,
        })
    end)
end

local function warnOnce(tag, err)
    if not Warned[tag] then
        Warned[tag] = true
        warn("[MVS Duels] " .. tag .. ": " .. tostring(err))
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

-- Dropdown da WindUI pode devolver texto ou tabela: pega sempre o texto
local function optionName(option)
    if type(option) == "table" then
        return option.Title or option.Name or option[1]
    end
    return option
end

--------------------------------------------------------------------
-- Lock On (FPS)
--------------------------------------------------------------------
-- * Um botão "LOCK ON" fica na tela (dá pra arrastar). No PC dá pra usar
--   também uma tecla (Lock Key).
-- * Ligado, a câmera mira sozinha no inimigo mais perto da sua mira
--   (centro da tela).
-- * Só trava em INIMIGOS (Team Check). Não trava em quem está atrás de
--   parede (Wall Check) nem em quem está com escudo de spawn.
-- * Matou o alvo: com Auto Switch ele já pega o próximo inimigo.
-- * Nenhum clique ou tecla virtual é enviado.
local Lock = {
    Enabled      = false,                  -- botão/tecla ligado
    Always       = false,                  -- Aimbot da aba Aimbot (sem apertar o botão)
    Target       = nil,                    -- jogador travado agora
    LastSeen     = 0,                      -- última vez que o alvo estava visível
    LastPick     = 0,                      -- última busca de alvo
    Select       = "Closest To Crosshair", -- Closest To Crosshair | Nearest
    Part         = "Head",                 -- Head | Body
    TeamCheck    = true,
    WallCheck    = true,
    IgnoreShield = true,
    AutoSwitch   = true,
    MaxDist      = 300,
    Smooth       = 0,                      -- 0..95 (0 = trava seco, sem delay)
    Predict      = 0,                      -- segundos de antecipação (0 = desligado)
    Key          = "None",                 -- tecla do PC
    PosLocked    = false,                  -- trava de posição do botão
    BtnSize      = 80,
    ShowDot      = true,                   -- ponto em cima do alvo
    DotSize      = 4,
    Gui          = nil,
    Button       = nil,
    Stroke       = nil,
    Dot          = nil,
    Label        = nil,
    Scale        = nil,
    Parts        = {},
    PosX         = 0,
    PosY         = 0,
}

-- Aimbot ligado (botão/tecla ou Aimbot sempre ligado)
local function lockActive()
    return Lock.Enabled or Lock.Always
end

local LOCK_POS_FILE   = "TSB_BU/LockButton.txt"
local LOCK_POS_LEGACY = "Buk/LockButton.txt" -- versões antigas
local LOCK_STEP_NAME  = "TSBBU_LockOn"

local LOCK_KEY_HOLD = "Right Mouse (Hold)"

local RayParams = RaycastParams.new()
RayParams.FilterType  = Enum.RaycastFilterType.Exclude
RayParams.IgnoreWater = true

-- Esse jogador é inimigo? (nunca é o seu time quando o Team Check está ligado)
local function isEnemy(plr, teamCheck)
    if plr == LocalPlayer then
        return false
    end
    if teamCheck == nil then
        teamCheck = Lock.TeamCheck
    end
    if not teamCheck then
        return true
    end

    -- 1) Times do Roblox (Team)
    local mine, theirs = LocalPlayer.Team, plr.Team
    if mine ~= nil or theirs ~= nil then
        return mine ~= theirs
    end

    -- 2) Jogos que guardam o time num atributo (no jogador ou no personagem)
    local a, b = LocalPlayer:GetAttribute("Team"), plr:GetAttribute("Team")
    if a ~= nil and b ~= nil then
        return a ~= b
    end
    local myChar, theirChar = LocalPlayer.Character, plr.Character
    if myChar and theirChar then
        a, b = myChar:GetAttribute("Team"), theirChar:GetAttribute("Team")
        if a ~= nil and b ~= nil then
            return a ~= b
        end
    end

    -- 3) Jogo sem times: todo mundo é inimigo
    return true
end

--------------------------------------------------------------------
-- ESP (Name / Distance / Health / Box usam a Drawing API; Highlight usa o do Roblox)
--------------------------------------------------------------------
local ESP = {
    Name         = false,
    Health       = false,
    Box          = false,
    Highlight    = false,
    TeamCheck    = true,
    Distance     = false,
    MaxDistance  = 400,
    Color        = Color3.fromRGB(255, 255, 255),
    HLAlpha      = 0.65, -- transparência do preenchimento do Highlight
    Objects      = {},
    Active       = false,
}

local HAS_DRAWING = type(Drawing) == "table" and type(Drawing.new) == "function"

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GREEN = Color3.fromRGB(0, 255, 0)
local RED   = Color3.fromRGB(255, 0, 0)

-- Cada "slot" é um desenho. Só é criado quando o recurso está ligado.
-- O 3º valor (true) indica que o desenho usa a cor escolhida no ESP.
local SLOT_SPEC = {
    Name       = { "Text", { Size = 14, Font = 2, Center = true, Outline = true, Color = WHITE }, true },
    HealthBack = { "Line", { Thickness = 4, Color = BLACK } },
    Health     = { "Line", { Thickness = 2, Color = GREEN } },
}

local CORNER_SLOTS = {}
for i = 1, 8 do
    local slot = "Corner" .. i
    CORNER_SLOTS[i] = slot
    SLOT_SPEC[slot] = { "Line", { Thickness = 2 }, true }
end

local FEATURE_SLOTS = {
    Name     = { "Name" },
    Distance = { "Name" },
    Health = { "HealthBack", "Health" },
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

    if not isEnemy(plr, ESP.TeamCheck) then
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

    -- Esp Name (só o apelido; sem apelido, mostra o user) + Esp Distance
    local label = ""
    if ESP.Name then
        label = plr.DisplayName
        if not label or label == "" then
            label = plr.Name
        end
    end
    if ESP.Distance then
        local meters = "[" .. floor(dist) .. "m]"
        label = (label ~= "") and (label .. " " .. meters) or meters
    end

    local nameD = setVis(obj, "Name", label ~= "")
    if nameD then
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
    local anyOn = ESP.Name or ESP.Distance or ESP.Health or ESP.Box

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
            ESP.Name, ESP.Distance, ESP.Health, ESP.Box = false, false, false, false
            pcall(clearESP)
            notify("O ESP foi desativado por causa de um erro (veja o console).", "x", 5)
        end
    end)

    connect(Players.PlayerRemoving, removeObject)
end

--------------------------------------------------------------------
-- Esp Highlight (funciona mesmo sem a Drawing API)
--------------------------------------------------------------------
local Highlight = { Folder = nil, Items = {}, Last = 0 }

local function mountHighlightFolder(folder)
    local parents = {}
    if type(gethui) == "function" then
        local ok, hui = pcall(gethui)
        if ok and hui then
            table.insert(parents, hui)
        end
    end
    table.insert(parents, game:GetService("CoreGui"))
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if pg then
        table.insert(parents, pg)
    end

    for _, parent in ipairs(parents) do
        local ok = pcall(function()
            folder.Parent = parent
        end)
        if ok and folder.Parent == parent then
            return true
        end
    end
    return false
end

local function getHighlightFolder()
    if Highlight.Folder and Highlight.Folder.Parent then
        return Highlight.Folder
    end
    local folder = Instance.new("Folder")
    folder.Name = "TSBBU_Highlight"
    if not mountHighlightFolder(folder) then
        folder:Destroy()
        return nil
    end
    Highlight.Folder = folder
    return folder
end

local function removeHighlight(plr)
    local hl = Highlight.Items[plr]
    if hl then
        Highlight.Items[plr] = nil
        pcall(function()
            hl:Destroy()
        end)
    end
end

local function clearHighlight()
    for plr in pairs(Highlight.Items) do
        removeHighlight(plr)
    end
    if Highlight.Folder then
        pcall(function()
            Highlight.Folder:Destroy()
        end)
        Highlight.Folder = nil
    end
end

local function applyHighlightColor()
    for _, hl in pairs(Highlight.Items) do
        pcall(function()
            hl.FillColor    = ESP.Color
            hl.OutlineColor = ESP.Color
        end)
    end
end

local function applyHighlightAlpha()
    for _, hl in pairs(Highlight.Items) do
        pcall(function()
            hl.FillTransparency = ESP.HLAlpha
        end)
    end
end

local function updateHighlight()
    if not ESP.Highlight then
        if next(Highlight.Items) ~= nil or Highlight.Folder then
            clearHighlight()
        end
        return
    end

    local folder = getHighlightFolder()
    if not folder then
        return
    end

    local _, myRoot = getRig()
    local camera = Workspace.CurrentCamera
    local origin = myRoot and myRoot.Position
        or (camera and camera.CFrame.Position)
        or Vector3.new(0, 0, 0)

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local char = plr.Character
            local hum  = char and char:FindFirstChildOfClass("Humanoid")
            local root = char and char:FindFirstChild("HumanoidRootPart")

            local show = hum ~= nil and root ~= nil and hum.Health > 0
                and (origin - root.Position).Magnitude <= ESP.MaxDistance
            if show and not isEnemy(plr, ESP.TeamCheck) then
                show = false
            end

            if show then
                local hl = Highlight.Items[plr]
                if not hl or not hl.Parent then
                    hl = Instance.new("Highlight")
                    hl.Name                = "Highlight"
                    hl.FillColor           = ESP.Color
                    hl.FillTransparency    = ESP.HLAlpha
                    hl.OutlineColor        = ESP.Color
                    hl.OutlineTransparency = 0
                    hl.DepthMode           = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent              = folder
                    Highlight.Items[plr]       = hl
                end
                if hl.Adornee ~= char then
                    hl.Adornee = char
                end
            else
                removeHighlight(plr)
            end
        end
    end
end

loop(RunService.Heartbeat, "Highlight", function()
    local now = os.clock()
    if now - Highlight.Last < 0.2 then
        return
    end
    Highlight.Last = now
    updateHighlight()
end)

connect(Players.PlayerRemoving, removeHighlight)

local drawingWarned = false

local function setESP(key, state)
    state = state and true or false

    -- O Highlight é do próprio Roblox, então não depende da Drawing API
    if key == "Highlight" then
        ESP.Highlight = state
        if not state then
            clearHighlight()
        end
        return
    end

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

-- Parte do alvo que a câmera mira
local function lockPartOf(char, which)
    if (which or Lock.Part) == "Head" then
        return char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
    end
    return char:FindFirstChild("HumanoidRootPart")
        or char:FindFirstChild("UpperTorso")
        or char:FindFirstChild("Torso")
end

-- Jogador vivo e com a parte necessária? Retorna humanoid, parte e personagem
local function lockAlive(plr, partName)
    local char = plr.Character
    if not char then
        return nil, nil, nil
    end
    local hum  = char:FindFirstChildOfClass("Humanoid")
    local part = lockPartOf(char, partName)
    if not hum or hum.Health <= 0 or not part then
        return nil, nil, nil
    end
    return hum, part, char
end

-- Escudo de spawn (ForceField): não vale a pena mirar
local function shielded(char)
    return Lock.IgnoreShield and char:FindFirstChildOfClass("ForceField") ~= nil
end

-- Tem parede entre a câmera e o alvo? (parte invisível e sem colisão não conta)
local function hasLineOfSight(part, char)
    local cam = Workspace.CurrentCamera
    if not cam then
        return true
    end

    local origin = cam.CFrame.Position
    local ignore = { cam, char }
    if LocalPlayer.Character then
        table.insert(ignore, LocalPlayer.Character)
    end

    for _ = 1, 4 do
        RayParams.FilterDescendantsInstances = ignore
        local hit = Workspace:Raycast(origin, part.Position - origin, RayParams)
        if not hit then
            return true
        end
        local inst = hit.Instance
        if inst.Transparency >= 0.9 and not inst.CanCollide then
            table.insert(ignore, inst)
        else
            return false
        end
    end
    return false
end

-- Escolhe o inimigo ideal: na tela, visível (se wallCheck) e o melhor
-- pela regra selectMode. Retorna jogador, parte e personagem.
local function pickTarget(cam, selectMode, wallCheck, partName)
    local camPos = cam.CFrame.Position
    local vs     = cam.ViewportSize
    local cx, cy = vs.X / 2, vs.Y / 2

    local best, bestPart, bestChar, bestScore = nil, nil, nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and isEnemy(plr) then
            local hum, part, char = lockAlive(plr, partName)
            if hum and not shielded(char) then
                local dist = (part.Position - camPos).Magnitude
                if dist <= Lock.MaxDist then
                    local sp, onScreen = cam:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local dx, dy = sp.X - cx, sp.Y - cy
                        local screenDist = math.sqrt(dx * dx + dy * dy)
                        local score = (selectMode == "Nearest") and dist or screenDist
                        if score < bestScore
                            and (not wallCheck or hasLineOfSight(part, char)) then
                            best, bestPart, bestChar, bestScore = plr, part, char, score
                        end
                    end
                end
            end
        end
    end

    return best, bestPart, bestChar
end

-- Alvo do Lock On / Aimbot
local function pickLockTarget(cam)
    local plr = pickTarget(cam, Lock.Select, Lock.WallCheck, Lock.Part)
    return plr
end

-- O alvo atual continua valendo? (vivo, inimigo, perto, visível)
local function targetStillValid(plr, camPos, now)
    if plr.Parent ~= Players or not isEnemy(plr) then
        return false
    end

    local hum, part, char = lockAlive(plr)
    if not hum or shielded(char) then
        return false
    end

    if (part.Position - camPos).Magnitude > Lock.MaxDist * 1.25 then
        return false
    end

    -- saiu da tela: solta o alvo (a câmera para de puxar)
    local cam = Workspace.CurrentCamera
    if not cam then
        return false
    end
    local _, onScreen = cam:WorldToViewportPoint(part.Position)
    if not onScreen then
        return false
    end

    if Lock.WallCheck then
        if hasLineOfSight(part, char) then
            Lock.LastSeen = now
        elseif now - Lock.LastSeen > 0.35 then
            -- ficou atrás da parede por mais de 0,35s: solta
            return false
        end
    end

    return true
end

--------------------------------------------------------------------
-- Visual do botão
--------------------------------------------------------------------
-- Cores do botão: parado (branco), procurando (amarelo) e travado (verde)
local LOCK_IDLE_ACCENT = Color3.fromRGB(255, 255, 255)
local LOCK_IDLE_BG     = Color3.fromRGB(14, 14, 18)
local LOCK_WAIT_ACCENT = Color3.fromRGB(255, 196, 60)
local LOCK_WAIT_BG     = Color3.fromRGB(34, 26, 8)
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

    local locked  = Lock.Target ~= nil
    local waiting = lockActive() and not locked

    local accent, bg = LOCK_IDLE_ACCENT, LOCK_IDLE_BG
    if locked then
        accent, bg = LOCK_ON_ACCENT, LOCK_ON_BG
    elseif waiting then
        accent, bg = LOCK_WAIT_ACCENT, LOCK_WAIT_BG
    end

    if Lock.Label then
        if locked then
            local name = tostring(Lock.Target.DisplayName or Lock.Target.Name)
            Lock.Label.Text = string.sub(name, 1, 9)
        elseif waiting then
            Lock.Label.Text = "BUSCANDO"
        else
            Lock.Label.Text = "LOCK ON"
        end
        tweenProps(Lock.Label, { TextColor3 = accent })
    end

    tweenProps(btn, { BackgroundColor3 = bg })

    if Lock.Stroke then
        tweenProps(Lock.Stroke, { Color = accent, Transparency = (locked or waiting) and 0 or 0.45 })
    end

    for _, part in ipairs(Lock.Parts) do
        if part:IsA("UIStroke") then
            tweenProps(part, { Color = accent })
        else
            tweenProps(part, { BackgroundColor3 = accent })
        end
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

--------------------------------------------------------------------
-- Ligar / desligar / trocar de alvo
--------------------------------------------------------------------
local function setTarget(plr)
    Lock.Target   = plr
    Lock.LastSeen = os.clock()
    updateLockButton()
end

local function clearTarget()
    Lock.Target = nil
    hideLockDot()
    updateLockButton()
end

local function setLockEnabled(state)
    state = state and true or false
    if Lock.Enabled == state then
        return
    end
    Lock.Enabled  = state
    Lock.Target   = nil
    Lock.LastPick = 0
    hideLockDot()
    updateLockButton()
end

local function startLock()
    setLockEnabled(true)

    local cam = Workspace.CurrentCamera
    if not cam then
        return
    end

    local plr = pickLockTarget(cam)
    if plr then
        setTarget(plr)
    elseif not Lock.AutoSwitch then
        setLockEnabled(false)
        notify("Nenhum inimigo na mira.", "x", 2)
    end
    -- com Auto Switch ligado, fica "BUSCANDO" até aparecer um inimigo
end

local function toggleLock()
    if Lock.Enabled then
        setLockEnabled(false)
    else
        startLock()
    end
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

    -- Texto embaixo: "LOCK ON", "BUSCANDO" ou o nome do alvo travado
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

    -- Toque: liga/desliga o lock. Arrastar: move o botão (se não estiver travado)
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
-- Tecla do PC (opcional)
--------------------------------------------------------------------
local function lockKeyMatches(input)
    local key = Lock.Key
    if key == "None" then
        return false
    end
    if key == LOCK_KEY_HOLD then
        return input.UserInputType == Enum.UserInputType.MouseButton2
    end
    return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode.Name == key
end

connect(UserInputService.InputBegan, function(input)
    if Unloaded or not lockKeyMatches(input) then
        return
    end
    if UserInputService:GetFocusedTextBox() then
        return -- digitando no chat
    end
    if Lock.Key == LOCK_KEY_HOLD then
        startLock()
    else
        toggleLock()
    end
end)

connect(UserInputService.InputEnded, function(input)
    if Lock.Key == LOCK_KEY_HOLD and input.UserInputType == Enum.UserInputType.MouseButton2 then
        setLockEnabled(false)
    end
end)

--------------------------------------------------------------------
-- Loop do lock
--------------------------------------------------------------------
local function lockStep(dt)
    if not lockActive() then
        return
    end

    local cam   = Workspace.CurrentCamera
    local myHum = getRig()

    -- você morreu (ou sem câmera): solta o alvo e espera o respawn
    if not cam or not myHum or myHum.Health <= 0 then
        if Lock.Target then
            clearTarget()
        end
        return
    end

    local now    = os.clock()
    local camPos = cam.CFrame.Position

    -- 1) o alvo atual ainda vale?
    local plr = Lock.Target
    if plr and not targetStillValid(plr, camPos, now) then
        if Lock.AutoSwitch or Lock.Always then
            clearTarget()
        else
            setLockEnabled(false)
            return
        end
        plr = nil
    end

    -- 2) sem alvo: procura o próximo inimigo (a cada 0,05 s)
    if not plr then
        if now - Lock.LastPick < 0.05 then
            return
        end
        Lock.LastPick = now
        plr = pickLockTarget(cam)
        if not plr then
            return
        end
        setTarget(plr)
    end

    local _, part, char = lockAlive(plr)
    if not part then
        return
    end

    -- 3) mira (com antecipação do movimento, se ligada)
    local aimPos = part.Position
    if Lock.Predict > 0 then
        local root = char:FindFirstChild("HumanoidRootPart")
        if root then
            aimPos = aimPos + root.AssemblyLinearVelocity * Lock.Predict
        end
    end

    local goal = CFrame.new(camPos, aimPos)
    if Lock.Smooth > 0 then
        -- suavização que não depende do FPS do aparelho
        local step  = clamp(dt or 0.016, 0, 0.1) * 60
        local alpha = 1 - (Lock.Smooth / 100) ^ step
        goal = cam.CFrame:Lerp(goal, alpha)
    end
    cam.CFrame = goal

    updateLockDot(part)
end

-- Por último no frame: nenhuma câmera do jogo consegue sobrescrever a mira
RunService:BindToRenderStep(LOCK_STEP_NAME, Enum.RenderPriority.Last.Value, function(dt)
    local ok, err = pcall(lockStep, dt)
    if not ok then
        warnOnce("Lock On", err)
    end
end)

buildLockButton()

--------------------------------------------------------------------
-- Main: WalkSpeed (velocidade de andar)
--------------------------------------------------------------------
-- * Ligado, força a velocidade do slider a cada frame (o respawn ou o jogo
--   não "resetam" ela).
-- * Desligado, devolve a velocidade que o personagem tinha antes.
local Movement = {
    Enabled  = false, -- toggle WalkSpeed ligado
    Speed    = 50,    -- velocidade alvo (16 = padrão do Roblox)
    Hum      = nil,   -- humanoid que estamos controlando
    Original = nil,   -- velocidade que ele tinha antes de a gente mexer
}

-- Devolve a velocidade original (se o personagem ainda existir)
local function restoreWalkSpeed()
    local hum = Movement.Hum
    if hum and hum.Parent and Movement.Original then
        pcall(function()
            hum.WalkSpeed = Movement.Original
        end)
    end
    Movement.Hum, Movement.Original = nil, nil
end

-- Aplica a velocidade no personagem atual
local function applyWalkSpeed()
    local hum = getRig()
    if not hum then
        return
    end
    if Movement.Hum ~= hum then
        -- personagem novo (ou primeira vez): guarda a velocidade original
        Movement.Hum      = hum
        Movement.Original = hum.WalkSpeed
    end
    if hum.WalkSpeed ~= Movement.Speed then
        hum.WalkSpeed = Movement.Speed
    end
end

loop(RunService.Heartbeat, "WalkSpeed", function()
    if Movement.Enabled then
        applyWalkSpeed()
    end
end)

--------------------------------------------------------------------
-- Unload (limpa tudo e fecha a janela)
--------------------------------------------------------------------
local function Cleanup()
    Ready = false

    Lock.Enabled = false
    Lock.Always  = false
    Lock.Target  = nil

    -- Main: devolve a velocidade original do personagem
    Movement.Enabled = false
    pcall(restoreWalkSpeed)

    -- ESP
    ESP.Name, ESP.Distance, ESP.Health, ESP.Box, ESP.Highlight = false, false, false, false, false

    for _, conn in ipairs(Connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    table.clear(Connections)

    pcall(clearESP)
    pcall(clearHighlight)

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
            Content = "Isso remove o script, desliga tudo e fecha a janela. Deseja continuar?",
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
-- Interface (3 abas: Main, Aimbot e ESP)
--------------------------------------------------------------------
local function newSection(tab, title, icon, opened)
    return tab:Section({
        Title     = title,
        Icon      = icon,
        Box       = true,
        BoxBorder = true,
        Opened    = opened ~= false,
    })
end

-- Aba 1: Main (WalkSpeed) -----------------------------------------
local MainTab = Window:Tab({
    Title = "Main",
    Icon  = "home",
})

local MovementSection = newSection(MainTab, "Movement", "footprints")

MovementSection:Toggle({
    Title = "WalkSpeed",
    Desc  = "Liga a velocidade de andar escolhida no slider abaixo",
    Flag  = "Main_WalkSpeed",
    Value = false,
    Callback = function(state)
        Movement.Enabled = state
        if not state then
            restoreWalkSpeed()
        end
        queueSave()
    end,
})

MovementSection:Slider({
    Title = "Speed",
    Desc  = "Velocidade de andar (16 = padrão do Roblox)",
    Flag  = "Main_Speed",
    Step  = 1,
    Value = { Min = 16, Max = 200, Default = 50 },
    Callback = function(value)
        Movement.Speed = clamp(value, 16, 200)
        queueSave()
    end,
})

-- Aba 2: Aimbot (Aimbot + Alvo + Mira + Botão + Settings) -----
local AimTab = Window:Tab({
    Title = "Aimbot",
    Icon  = "crosshair",
})

local AimbotSection = newSection(AimTab, "Aimbot", "crosshair")

AimbotSection:Toggle({
    Title = "Aimbot",
    Desc  = "Mira sozinho no inimigo mais perto da mira, sem apertar o botão LOCK ON. Usa o Team Check, Wall Check e Smoothness das seções Alvo e Mira",
    Flag  = "Aim_Always",
    Value = false,
    Callback = function(state)
        Lock.Always   = state
        Lock.LastPick = 0
        if not state and not Lock.Enabled then
            clearTarget()
        else
            updateLockButton()
        end
        queueSave()
    end,
})

local TargetSection = newSection(AimTab, "Alvo", "crosshair")

TargetSection:Toggle({
    Title = "Team Check",
    Desc  = "Só trava em inimigos, nunca no seu time. Se o jogo for todos contra todos e não travar em ninguém, desligue",
    Flag  = "Lock_TeamCheck",
    Value = true,
    Callback = function(state)
        Lock.TeamCheck = state
        if Lock.Target and not isEnemy(Lock.Target) then
            clearTarget()
        end
        queueSave()
    end,
})

TargetSection:Toggle({
    Title = "Wall Check",
    Desc  = "Não trava em quem está atrás de parede",
    Flag  = "Lock_WallCheck",
    Value = true,
    Callback = function(state)
        Lock.WallCheck = state
        queueSave()
    end,
})

TargetSection:Toggle({
    Title = "Ignore Spawn Shield",
    Desc  = "Ignora quem acabou de nascer e está com escudo (ForceField)",
    Flag  = "Lock_IgnoreShield",
    Value = true,
    Callback = function(state)
        Lock.IgnoreShield = state
        queueSave()
    end,
})

TargetSection:Toggle({
    Title = "Auto Switch",
    Desc  = "Matou o alvo? Já trava no próximo inimigo. Desligado: o lock desliga quando o alvo morre",
    Flag  = "Lock_AutoSwitch",
    Value = true,
    Callback = function(state)
        Lock.AutoSwitch = state
        queueSave()
    end,
})

TargetSection:Dropdown({
    Title  = "Aim Part",
    Desc   = "Parte do corpo que a mira segue",
    Flag   = "Lock_Part",
    Values = { "Head", "Body" },
    Value  = "Head",
    Callback = function(option)
        local name = optionName(option)
        if name == "Head" or name == "Body" then
            Lock.Part = name
        end
        queueSave()
    end,
})

TargetSection:Dropdown({
    Title  = "Target Select",
    Desc   = "Closest To Crosshair: o mais perto da mira. Nearest: o mais perto de você",
    Flag   = "Lock_Select",
    Values = { "Closest To Crosshair", "Nearest" },
    Value  = "Closest To Crosshair",
    Callback = function(option)
        local name = optionName(option)
        if name == "Closest To Crosshair" or name == "Nearest" then
            Lock.Select = name
        end
        queueSave()
    end,
})

-- Mira -------------------------------------------------------------
local AimSection = newSection(AimTab, "Mira", "target")

AimSection:Slider({
    Title = "Max Distance",
    Desc  = "Distância máxima do alvo (studs)",
    Flag  = "Lock_MaxDist",
    Step  = 25,
    Value = { Min = 50, Max = 2000, Default = 300 },
    Callback = function(value)
        Lock.MaxDist = clamp(value, 50, 2000)
        queueSave()
    end,
})

AimSection:Slider({
    Title = "Smoothness",
    Desc  = "0 = trava seco, sem delay. Quanto maior, mais suave a câmera vai até o alvo",
    Flag  = "Lock_Smooth",
    Step  = 5,
    Value = { Min = 0, Max = 95, Default = 0 },
    Callback = function(value)
        Lock.Smooth = clamp(value, 0, 95)
        queueSave()
    end,
})

AimSection:Slider({
    Title = "Prediction",
    Desc  = "Mira um pouco à frente de quem está correndo. 0 = desligado",
    Flag  = "Lock_Predict",
    Step  = 1,
    Value = { Min = 0, Max = 30, Default = 0 },
    Callback = function(value)
        Lock.Predict = clamp(value, 0, 30) / 100
        queueSave()
    end,
})

-- Botão / tecla ----------------------------------------------------
local ButtonSection = newSection(AimTab, "Botão LOCK ON", "mouse-pointer-click", false)

ButtonSection:Toggle({
    Title = "Show Button",
    Desc  = "Mostra o botão LOCK ON na tela (toque para ligar/desligar)",
    Flag  = "Lock_ShowButton",
    Value = true,
    Callback = function(state)
        if Lock.Button then
            Lock.Button.Visible = state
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

ButtonSection:Dropdown({
    Title  = "Lock Key (PC)",
    Desc   = "Tecla para ligar/desligar o lock no PC. \"" .. LOCK_KEY_HOLD .. "\": trava enquanto você segura o botão direito do mouse",
    Flag   = "Lock_Key",
    Values = { "None", "Q", "E", "Z", "X", "C", "V", "G", LOCK_KEY_HOLD },
    Value  = "None",
    Callback = function(option)
        local name = optionName(option)
        if type(name) == "string" then
            if Lock.Key == LOCK_KEY_HOLD and name ~= LOCK_KEY_HOLD then
                setLockEnabled(false)
            end
            Lock.Key = name
        end
        queueSave()
    end,
})

-- Settings ---------------------------------------------------------
local SettingsSection = newSection(AimTab, "Settings", "settings", false)

SettingsSection:Toggle({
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

SettingsSection:Button({
    Title = "Save Settings",
    Desc  = "Salva agora todas as configurações (também salva sozinho 2s depois de qualquer mudança)",
    Icon  = "save",
    Callback = function()
        if not Config then
            notify("Não foi possível salvar: o sistema de config da WindUI não está disponível.", "x", 4)
            return
        end
        saveToken = saveToken + 1 -- cancela algum auto-save que estava na fila
        local ok, res = pcall(function()
            return Config:Save()
        end)
        saveLockPos() -- posição do botão LOCK ON
        if ok and res ~= false then
            notify("Configurações salvas!", "check", 2.5)
        else
            notify("Erro ao salvar as configurações.", "x", 4)
            warn("[MVS Duels] Save Settings: " .. tostring(res))
        end
    end,
})

SettingsSection:Button({
    Title = "Unload Script",
    Desc  = "Remove o script, desliga tudo e fecha a janela",
    Icon  = "trash-2",
    Callback = function()
        confirmUnload()
    end,
})

-- Aba 3: ESP -------------------------------------------------------
local EspTab = Window:Tab({
    Title = "ESP",
    Icon  = "eye",
})

local EspSection = newSection(EspTab, "ESP", "scan-eye")

EspSection:Toggle({
    Title = "Esp Name",
    Desc  = "Mostra o apelido do jogador (se ele não tiver, mostra o user)",
    Flag  = "Esp_Name",
    Value = false,
    Callback = function(state)
        setESP("Name", state)
        queueSave()
    end,
})

EspSection:Toggle({
    Title = "Esp Distance",
    Desc  = "Mostra a distância até o jogador",
    Flag  = "Esp_Distance",
    Value = false,
    Callback = function(state)
        setESP("Distance", state)
        queueSave()
    end,
})

EspSection:Toggle({
    Title = "Esp Health",
    Desc  = "Mostra a barra de vida dos jogadores",
    Flag  = "Esp_Health",
    Value = false,
    Callback = function(state)
        setESP("Health", state)
        queueSave()
    end,
})

EspSection:Toggle({
    Title = "Esp Highlight",
    Desc  = "Contorno e brilho ao redor dos jogadores, dá pra ver através da parede",
    Flag  = "Esp_Highlight",
    Value = false,
    Callback = function(state)
        setESP("Highlight", state)
        queueSave()
    end,
})

EspSection:Toggle({
    Title = "Esp Box Corner",
    Desc  = "Caixa em cantos ao redor dos jogadores",
    Flag  = "Esp_BoxCorner",
    Value = false,
    Callback = function(state)
        setESP("Box", state)
        queueSave()
    end,
})

local EspOptionsSection = newSection(EspTab, "ESP Options", "sliders-horizontal")

EspOptionsSection:Toggle({
    Title = "Team Check",
    Desc  = "Mostra o ESP só nos inimigos (esconde o seu time)",
    Flag  = "Esp_TeamCheck",
    Value = true,
    Callback = function(state)
        ESP.TeamCheck = state
        queueSave()
    end,
})

EspOptionsSection:Slider({
    Title = "Max Distance",
    Desc  = "Distância máxima para mostrar o ESP (studs). Mais baixo = só quem está na sua arena",
    Flag  = "Esp_MaxDistance",
    Step  = 50,
    Value = { Min = 100, Max = 5000, Default = 400 },
    Callback = function(value)
        ESP.MaxDistance = value
        queueSave()
    end,
})

EspOptionsSection:Colorpicker({
    Title   = "Esp Color",
    Desc    = "Cor do nome, da caixa e do highlight (padrão: branco)",
    Flag    = "Esp_Color",
    Default = Color3.fromRGB(255, 255, 255),
    Callback = function(color)
        ESP.Color = color
        applyESPColor()
        applyHighlightColor()
        queueSave()
    end,
})

EspOptionsSection:Slider({
    Title = "Highlight Transparency",
    Desc  = "Transparência do preenchimento do Esp Highlight. 0 = bem cheio, 100 = só o contorno",
    Flag  = "Esp_HighlightTransparency",
    Step  = 5,
    Value = { Min = 0, Max = 100, Default = 65 },
    Callback = function(value)
        ESP.HLAlpha = clamp(value, 0, 100) / 100
        applyHighlightAlpha()
        queueSave()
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

-- Garante que o botão reflita a config carregada
if Lock.Button then
    Lock.Button.Size = UDim2.fromOffset(Lock.BtnSize, Lock.BtnSize)
    setLockPos(Lock.PosX, Lock.PosY)
end

-- Abre direto na aba Main
pcall(function()
    MainTab:Select()
end)

notify("MVS Duels v" .. VERSION .. " carregado! Toque no botão MVS Duels para abrir/fechar o menu.", "check", 4)
