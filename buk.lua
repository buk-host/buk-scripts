--[[
    TSB BU  |  by Nobody  |  v4.13
    UI  : WindUI
    Abas: Lock On | Combo | ESP | Misc | Settings
    Menu: RightShift (pode ser trocado em Settings > Menu Key)

    v4.13:
      - Combo: o script acha o remote de soco sozinho (aceita
        UnreliableRemoteEvent, procura dentro do personagem e espera ele
        aparecer logo depois de respawnar)
      - Combo > Punch Remote (novo): "Detect Punch (M1)" aprende o remote e
        os argumentos do SEU soco de verdade e salva pra próxima vez.
        Se o TSB mudar o remote de novo, é só apertar o botão e dar um M1
      - "Test Punch" manda 1 soco; "Reset Detected" apaga o que foi aprendido
      - Se não achar nada, o console (F9) mostra o que o jogo mandou na hora
        do soco, pra dar pra ajustar na mão

    v4.12:
      - Nova aba "Combo": botão na tela que manda os socos (M1), pula e dá
        mais um soco junto com o pulo. Dá pra arrastar o botão e ajustar
        quantos socos, o tempo entre eles e o tempo do soco do pulo
      - "Lock Buttons Position" e "Buttons Size" valem pros dois botões
      - Lock On: com a posição travada, uma tremida no dedo não cancela
        mais o toque

    v4.11:
      - Lock On sem delay:
          * a câmera trava seco no alvo (Smoothness removido)
          * o lock liga na hora que você encosta no botão (antes só
            ligava quando soltava o dedo)
          * o lock roda por último no frame, então nenhum script do jogo
            mexe na câmera depois da nossa mira
          * o botão troca de cor mais rápido

    v4.10:
      - Janela de Desempenho bem menor (boa pro celular), sem avatar e
        sem nome; arrasta segurando em qualquer parte dela

    v4.9:
      - Janela de Perfil agora mostra só o Desempenho (FPS e Ping)

    v4.8:
      - Avatar no canto da janela: nome fixo "Player Feio" no lugar do nome
        real (que não cabia); continua clicável e abre o Perfil

    v4.6:
      - Clicar no avatar (canto da janela) abre uma janela de Perfil

    v4.5:
      - Removidas as descrições (texto embaixo do título) de todas as
        funções da interface

    v4.4:
      - Settings > Configuration: novo botão "Save" (salva na hora);
        removido o botão "Rejoin Server"
      - Nova aba "Misc" com o toggle "Anti-Fling"
      - ESP Options: Max Distance padrão e limite = 600;
        Highlight Transparency padrão = 100

    v4.3:
      - Esp Highlight: slider "Highlight Transparency" (0 = bem cheio,
        100 = só o contorno)

    v4.2:
      - ESP: "Esp Chams" virou "Esp Highlight"; novo "Esp Distance"
        (a distância agora é separada do nome); Max Distance e Esp Color
        (padrão: branco)
      - Esp Name mostra só o apelido do jogador; sem apelido, mostra o user
      - Lock On: Smoothness de volta
]]

local VERSION = "4.13"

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
local HttpService      = game:GetService("HttpService")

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

-- Clique no avatar abre a janela de Perfil (definida mais abaixo)
local toggleProfile = nil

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
        Callback  = function()
            if toggleProfile then
                toggleProfile()
            end
        end,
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

-- Nome fixo ao lado do avatar (o nome real é grande e não cabe).
-- Troque o texto aqui se quiser outro nome.
local AVATAR_NAME = "Player Feio"

pcall(function()
    local root = Window.UIElements and Window.UIElements.Main
    if not root then
        return
    end
    for _, obj in ipairs(root:GetDescendants()) do
        if obj:IsA("TextLabel") and obj.Name == "DisplayName" and obj:FindFirstAncestor("UserIcon") then
            obj.Text = AVATAR_NAME

            -- esconde a linha do @user (era a que ficava cortada)
            local userName = obj.Parent:FindFirstChild("UserName")
            if userName then
                userName.Visible = false
            end
            break
        end
    end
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
-- ESP (Name / Distance / Health / Box usam a Drawing API; Highlight usa o do Roblox)
--------------------------------------------------------------------
local ESP = {
    Name         = false,
    Health       = false,
    Box          = false,
    Highlight    = false,
    TeamCheck    = false,
    Distance     = false,
    MaxDistance  = 600,
    Color        = Color3.fromRGB(255, 255, 255),
    HLAlpha      = 1,    -- transparência do preenchimento do Highlight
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
            if show and ESP.TeamCheck and plr.Team ~= nil and plr.Team == LocalPlayer.Team then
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
            TweenInfo.new(time or 0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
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

    -- Toque: liga/solta o lock NA HORA em que você encosta (sem esperar soltar
    -- o dedo). Se virar um arrasto, o toque é desfeito e o botão se move
    -- (se a posição não estiver travada).
    local pressInput, pressStart, btnStartX, btnStartY, dragged = nil, nil, 0, 0, false
    local prevTarget = nil -- alvo que existia antes do toque (pra desfazer no arrasto)

    connect(btn.InputBegan, function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
            pressInput = input
            pressStart = input.Position
            btnStartX, btnStartY = Lock.PosX, Lock.PosY
            dragged = false
            prevTarget = Lock.Target
            tweenProps(scale, { Scale = 0.92 }, 0.08)
            toggleLock()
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
        -- com a posição travada o botão não se mexe, então tremida no dedo
        -- não conta como arrasto e o toque continua valendo
        if not Lock.PosLocked and math.abs(dx) + math.abs(dy) > 12 then
            if not dragged then
                -- era arrasto, não toque: volta ao estado de antes
                if prevTarget then
                    Lock.Target = prevTarget
                    updateLockButton()
                else
                    releaseLock()
                end
            end
            dragged = true
        end
        if dragged then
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
        if dragged and not Lock.PosLocked then
            saveLockPos()
        end
        dragged = false
        prevTarget = nil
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
        -- sobe a câmera e trava seco no alvo (sem suavização, sem delay)
        local from = cam.CFrame.Position + Vector3.new(0, Lock.CamHeight, 0)
        cam.CFrame = CFrame.new(from, part.Position)
    end

    updateLockDot(part)
end

-- Por último no frame (depois da câmera do Roblox e de qualquer script do
-- jogo), para a nossa mira sempre valer e não ter nem 1 frame de atraso
RunService:BindToRenderStep(LOCK_STEP_NAME, Enum.RenderPriority.Last.Value + 1, function()
    local ok, err = pcall(lockStep)
    if not ok then
        warnOnce("Lock On", err)
    end
end)

buildLockButton()

--------------------------------------------------------------------
-- Combo (botão na tela: socos + pulo com soco)
--------------------------------------------------------------------
-- * Um botão "COMBO" fica na tela (dá pra arrastar, igual ao do Lock On).
-- * Toque: manda os socos (M1), pula e dá mais um soco junto com o pulo.
-- * Os socos vão pro jogo do mesmo jeito que o clique/toque manda (pelo
--   RemoteEvent do personagem). Nenhum clique ou tecla virtual é enviado.
-- * O remote é procurado sozinho. Se o TSB mudar ele, vá em
--   Combo > Punch Remote > "Detect Punch (M1)" e dê um soco normal: o
--   script aprende o remote e os argumentos certos e salva.
-- * Os três nomes abaixo são só o PADRÃO (usado quando nada foi detectado).
local PUNCH_REMOTE  = "Communicate"      -- RemoteEvent dentro do personagem
local PUNCH_PRESS   = "LeftClick"        -- apertar o M1 (soco)
local PUNCH_RELEASE = "LeftClickRelease" -- soltar o M1
local PUNCH_FILE    = "TSB_BU/PunchRemote.json"

local Combo = {
    Punches  = 3,     -- socos antes do pulo
    Delay    = 0.35,  -- segundos entre os socos
    JumpWait = 0,     -- segundos entre o pulo e o soco do pulo (0 = juntos)
    Running  = false,
    Token    = 0,     -- muda a cada cancelamento (para o combo em andamento)
    Gui      = nil,
    Button   = nil,
    Stroke   = nil,
    Label    = nil,
    Sub      = nil,
    Scale    = nil,
    PosX     = 0,
    PosY     = 0,
}

local COMBO_POS_FILE   = "TSB_BU/ComboButton.txt"
local COMBO_RUN_ACCENT = Color3.fromRGB(255, 170, 60)
local COMBO_RUN_BG     = Color3.fromRGB(32, 20, 6)

local function updateComboButton()
    local btn = Combo.Button
    if not btn or not btn.Parent then
        return
    end
    local running = Combo.Running
    local accent  = running and COMBO_RUN_ACCENT or LOCK_IDLE_ACCENT
    if Combo.Label then
        tweenProps(Combo.Label, { TextColor3 = accent })
    end
    tweenProps(btn, { BackgroundColor3 = running and COMBO_RUN_BG or LOCK_IDLE_BG })
    if Combo.Stroke then
        tweenProps(Combo.Stroke, { Color = accent, Transparency = running and 0 or 0.45 })
    end
end

local function refreshComboText()
    if Combo.Sub then
        Combo.Sub.Text = string.format("x%d + JUMP", Combo.Punches)
    end
end

--------------------------------------------------------------------
-- Remote do soco: achado sozinho ou aprendido com o seu soco de verdade
--------------------------------------------------------------------
-- Learned: o que o "Detect Punch (M1)" aprendeu
--   Name    nome do remote
--   Path    caminho a partir do game (nil = fica dentro do personagem)
--   Press   argumentos do soco (apertar)
--   Release argumentos de soltar (pode não existir)
local Learned = { Name = nil, Path = nil, Press = nil, Release = nil }
local Learn   = { Listening = false, Hooked = false, Queue = {} }

local function isRemote(obj)
    return typeof(obj) == "Instance" and obj:IsA("BaseRemoteEvent")
end

-- Nomes de cima até o remote (ex.: {"ReplicatedStorage", "Remotes", "Hit"})
local function pathOf(inst)
    local names, cur = {}, inst
    while cur and cur ~= game do
        table.insert(names, 1, cur.Name)
        cur = cur.Parent
    end
    return names
end

-- Texto curto dos argumentos (só pro console)
local function describeArgs(args)
    local first = args[1]
    if type(first) == "table" then
        local parts = {}
        for key, value in pairs(first) do
            table.insert(parts, tostring(key) .. "=" .. tostring(value))
            if #parts >= 6 then
                break
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(first)
end

local function saveLearned()
    if type(writefile) ~= "function" or not Learned.Name then
        return
    end
    -- se os argumentos tiverem algo que o JSON não aceita, vale só nesta sessão
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("TSB_BU") then
            makefolder("TSB_BU")
        end
        writefile(PUNCH_FILE, HttpService:JSONEncode({
            Name    = Learned.Name,
            Path    = Learned.Path,
            Press   = Learned.Press,
            Release = Learned.Release,
        }))
    end)
end

local function loadLearned()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return
    end
    pcall(function()
        if not isfile(PUNCH_FILE) then
            return
        end
        local data = HttpService:JSONDecode(readfile(PUNCH_FILE))
        if type(data) == "table" and type(data.Name) == "string" and type(data.Press) == "table" then
            Learned.Name    = data.Name
            Learned.Path    = (type(data.Path) == "table") and data.Path or nil
            Learned.Press   = data.Press
            Learned.Release = (type(data.Release) == "table") and data.Release or nil
        end
    end)
end

local function clearLearned()
    Learned.Name, Learned.Path, Learned.Press, Learned.Release = nil, nil, nil, nil
    if type(isfile) == "function" and type(delfile) == "function" then
        pcall(function()
            if isfile(PUNCH_FILE) then
                delfile(PUNCH_FILE)
            end
        end)
    end
end

-- Acha de novo o remote aprendido (some e volta quando você respawna)
local function resolveLearned()
    if not Learned.Name then
        return nil
    end

    local found
    if type(Learned.Path) == "table" then
        found = game
        for _, name in ipairs(Learned.Path) do
            found = found and found:FindFirstChild(name)
        end
    else
        local char = LocalPlayer.Character
        found = char and char:FindFirstChild(Learned.Name, true)
    end

    if found and found ~= game and isRemote(found) then
        return found
    end
    return nil
end

-- Retorna: remote, argumentos de apertar, argumentos de soltar (ou nil)
local function getPunchTarget()
    local char = LocalPlayer.Character
    if not char then
        return nil
    end

    -- 1) o que o "Detect Punch (M1)" aprendeu
    local learned = resolveLearned()
    if learned then
        return learned, Learned.Press, Learned.Release
    end

    -- 2) o nome padrão (em qualquer lugar do personagem; espera um pouco
    --    caso você tenha acabado de respawnar)
    local remote = char:FindFirstChild(PUNCH_REMOTE, true) or char:WaitForChild(PUNCH_REMOTE, 1)
    if isRemote(remote) then
        return remote,
            { Goal = PUNCH_PRESS,   Mobile = true },
            { Goal = PUNCH_RELEASE, Mobile = true }
    end

    return nil
end

local lastNoRemote = 0

local function notifyNoRemote()
    local now = os.clock()
    if now - lastNoRemote < 5 then
        return
    end
    lastNoRemote = now
    notify("Não achei o remote do soco. Vá em Combo > Detect Punch (M1) e dê um soco.", "x", 5)
end

-- Hook (só quando você aperta "Detect Punch"): guarda tudo que o jogo manda
-- pro servidor, e a análise é feita fora do hook. Fora da detecção o hook
-- não faz nada.
local function installPunchHook()
    if Learn.Hooked then
        return true
    end
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
        return false
    end

    local ok = pcall(function()
        local old
        local function hook(self, ...)
            -- getnamecallmethod tem que ser a primeira coisa
            local method = getnamecallmethod()
            if Learn.Listening and method == "FireServer" and typeof(self) == "Instance"
                and not (type(checkcaller) == "function" and checkcaller()) then
                local queue = Learn.Queue
                if #queue < 300 then
                    queue[#queue + 1] = { Remote = self, Args = { ... } }
                end
            end
            return old(self, ...)
        end

        local wrapped = hook
        if type(newcclosure) == "function" then
            wrapped = newcclosure(hook)
        end
        old = hookmetamethod(game, "__namecall", wrapped)
    end)

    Learn.Hooked = ok
    return ok
end

local function isClickGoal(goal)
    local g = string.lower(goal)
    return string.find(g, "click", 1, true) ~= nil
        or string.find(g, "m1", 1, true) ~= nil
        or string.find(g, "punch", 1, true) ~= nil
        or string.find(g, "attack", 1, true) ~= nil
end

-- Botão "Detect Punch (M1)": ouve 8s e aprende o remote do seu soco
local function detectPunch()
    if Learn.Listening then
        notify("Já estou ouvindo. Dê um soco (M1) no jogo!", "info", 2)
        return
    end
    if not installPunchHook() then
        notify("Seu executor não suporta hookmetamethod, então não dá pra detectar.", "x", 4)
        return
    end

    Learn.Queue     = {}
    Learn.Listening = true
    notify("Ouvindo por 8s: dê UM soco normal (M1) no jogo agora.", "info", 4)

    task.spawn(function()
        local seen, seenCount = {}, 0
        local remote, press, release = nil, nil, nil
        local deadline = os.clock() + 8
        local doneAt = nil

        while not Unloaded and os.clock() < deadline do
            task.wait(0.1)

            local queue = Learn.Queue
            Learn.Queue = {}

            for _, item in ipairs(queue) do
                local r, args = item.Remote, item.Args
                if isRemote(r) then
                    -- anota no log (sem repetir)
                    if seenCount < 40 then
                        local line = table.concat(pathOf(r), ".") .. "  " .. describeArgs(args)
                        if not seen[line] then
                            seen[line] = true
                            seenCount = seenCount + 1
                        end
                    end

                    local first = args[1]
                    local goal = type(first) == "table" and first.Goal or nil
                    if type(goal) == "string" and isClickGoal(goal) then
                        local isRelease = string.find(string.lower(goal), "release", 1, true) ~= nil
                        if isRelease then
                            if press and not release and r == remote then
                                release = first
                            end
                        elseif not press then
                            press, remote = first, r
                            doneAt = os.clock() + 0.6 -- espera um pouco o "soltar"
                        end
                    end
                end
            end

            if doneAt and os.clock() >= doneAt then
                break
            end
        end

        Learn.Listening = false
        Learn.Queue     = {}

        if Unloaded then
            return
        end

        if press and remote and remote.Parent then
            local char = LocalPlayer.Character
            Learned.Name = remote.Name
            if char and remote:IsDescendantOf(char) then
                Learned.Path = nil -- fica dentro do personagem: acha de novo a cada respawn
            else
                Learned.Path = pathOf(remote)
            end
            Learned.Press   = table.clone(press)
            Learned.Release = release and table.clone(release) or nil
            saveLearned()
            notify(
                string.format("Soco detectado: %s (%s). Já pode usar o Combo!", remote.Name, tostring(press.Goal)),
                "check",
                5
            )
            return
        end

        -- não achou: mostra no console o que o jogo mandou
        if seenCount > 0 then
            warn("[TSB BU] Não identifiquei o soco. O jogo mandou isto durante a detecção:")
            for line in pairs(seen) do
                warn("   " .. line)
            end
            notify("Não identifiquei o soco. Veja o console (F9) e me mande o que apareceu.", "x", 6)
        else
            notify("Não captei nada. Você deu o soco (M1) durante os 8 segundos?", "x", 5)
        end
    end)
end

-- Um soco (M1), igual ao que o jogo manda quando você clica/toca
local function comboPunch()
    local remote, press, release = getPunchTarget()
    if not remote then
        return false
    end

    remote:FireServer(press)
    if release then
        task.delay(0.04, function()
            pcall(function()
                remote:FireServer(release)
            end)
        end)
    end
    return true
end

loadLearned()

local function comboJump()
    local hum = getRig()
    if not hum or hum.Health <= 0 then
        return
    end
    hum.Jump = true
    pcall(function()
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end)
end

-- Para o combo que estiver rodando (os socos que faltam não saem)
local function cancelCombo()
    Combo.Token   = Combo.Token + 1
    Combo.Running = false
    updateComboButton()
end

-- Socos, depois pulo + soco juntos. Tocar de novo enquanto roda não faz nada.
local function runCombo()
    if Combo.Running then
        return
    end
    local hum = getRig()
    if not hum or hum.Health <= 0 then
        return
    end

    Combo.Token   = Combo.Token + 1
    Combo.Running = true
    local id = Combo.Token
    updateComboButton()

    task.spawn(function()
        -- ainda é este combo, o script está ligado e você está vivo?
        local function alive()
            local h = getRig()
            return id == Combo.Token and not Unloaded and h ~= nil and h.Health > 0
        end

        local ok, err = pcall(function()
            for _ = 1, Combo.Punches do
                if not alive() then
                    return
                end
                if not comboPunch() then
                    notifyNoRemote()
                    return
                end
                task.wait(Combo.Delay)
            end

            if not alive() then
                return
            end
            comboJump()
            if Combo.JumpWait > 0 then
                task.wait(Combo.JumpWait)
                if not alive() then
                    return
                end
            end
            comboPunch()
        end)
        if not ok then
            warnOnce("Combo", err)
        end

        if id == Combo.Token then
            Combo.Running = false
            updateComboButton()
        end
    end)
end

local function clampComboPos(x, y)
    local size = Combo.Gui and Combo.Gui.AbsoluteSize or Vector2.new(1280, 720)
    local s = Lock.BtnSize
    return clamp(x, 0, max(size.X - s, 0)), clamp(y, 0, max(size.Y - s, 0))
end

local function setComboPos(x, y)
    x, y = clampComboPos(x, y)
    Combo.PosX, Combo.PosY = x, y
    if Combo.Button then
        -- (x, y) é o canto de cima à esquerda; o botão usa o centro como âncora
        local half = Lock.BtnSize / 2
        Combo.Button.Position = UDim2.fromOffset(x + half, y + half)
    end
end

local function saveComboPos()
    if type(writefile) ~= "function" then
        return
    end
    pcall(function()
        if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder("TSB_BU") then
            makefolder("TSB_BU")
        end
        writefile(COMBO_POS_FILE, string.format("%d,%d", floor(Combo.PosX + 0.5), floor(Combo.PosY + 0.5)))
    end)
end

local function loadComboPos()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then
        return nil, nil
    end
    local ok, text = pcall(function()
        if isfile(COMBO_POS_FILE) then
            return readfile(COMBO_POS_FILE)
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

local function resizeComboButton(size)
    if Combo.Button then
        Combo.Button.Size = UDim2.fromOffset(size, size)
        setComboPos(Combo.PosX, Combo.PosY) -- mantém dentro da tela
    end
end

local function buildComboButton()
    local gui = Instance.new("ScreenGui")
    gui.Name           = "TSBBU_Combo"
    gui.ResetOnSpawn   = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder   = 999
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

    if not mountLockGui(gui) then
        warnOnce("Combo", "não consegui criar o botão na tela")
        pcall(function()
            gui:Destroy()
        end)
        return
    end
    Combo.Gui = gui

    -- Mesmo visual do botão do Lock On: quadrado arredondado escuro
    local btn = Instance.new("TextButton")
    btn.Name                   = "Combo"
    btn.AutoButtonColor        = false
    btn.AnchorPoint            = Vector2.new(0.5, 0.5)
    btn.Size                   = UDim2.fromOffset(Lock.BtnSize, Lock.BtnSize)
    btn.BackgroundColor3       = LOCK_IDLE_BG
    btn.BackgroundTransparency = 0.15
    btn.BorderSizePixel        = 0
    btn.Text                   = ""
    btn.Parent                 = gui
    Combo.Button = btn

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.28, 0)
    corner.Parent = btn

    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Thickness       = 2
    stroke.Transparency    = 0.45
    stroke.Color           = LOCK_IDLE_ACCENT
    stroke.Parent          = btn
    Combo.Stroke = stroke

    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Color    = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(175, 175, 185))
    gradient.Parent   = btn

    local scale = Instance.new("UIScale")
    scale.Scale  = 1
    scale.Parent = btn
    Combo.Scale  = scale

    -- Texto grande: COMBO
    local label = Instance.new("TextLabel")
    label.Name                   = "Label"
    label.BackgroundTransparency = 1
    label.AnchorPoint            = Vector2.new(0.5, 0.5)
    label.Position               = UDim2.fromScale(0.5, 0.42)
    label.Size                   = UDim2.fromScale(0.9, 0.3)
    label.Font                   = Enum.Font.GothamBold
    label.Text                   = "COMBO"
    label.TextColor3             = LOCK_IDLE_ACCENT
    label.TextScaled             = true
    label.Parent                 = btn
    Combo.Label = label

    local labelLimit = Instance.new("UITextSizeConstraint")
    labelLimit.MinTextSize = 6
    labelLimit.MaxTextSize = 16
    labelLimit.Parent      = label

    -- Texto pequeno: o que o combo faz (ex.: "x3 + JUMP")
    local sub = Instance.new("TextLabel")
    sub.Name                   = "Sub"
    sub.BackgroundTransparency = 1
    sub.AnchorPoint            = Vector2.new(0.5, 0.5)
    sub.Position               = UDim2.fromScale(0.5, 0.74)
    sub.Size                   = UDim2.fromScale(0.9, 0.18)
    sub.Font                   = Enum.Font.Gotham
    sub.TextColor3             = Color3.fromRGB(170, 170, 180)
    sub.TextScaled             = true
    sub.Parent                 = btn
    Combo.Sub = sub
    refreshComboText()

    local subLimit = Instance.new("UITextSizeConstraint")
    subLimit.MinTextSize = 5
    subLimit.MaxTextSize = 11
    subLimit.Parent      = sub

    -- posição inicial: a salva, ou logo abaixo do botão do Lock On
    local sx, sy = loadComboPos()
    if sx and sy then
        setComboPos(sx, sy)
    elseif Lock.Gui then
        setComboPos(Lock.PosX, Lock.PosY + Lock.BtnSize + 14)
    else
        local size = gui.AbsoluteSize
        setComboPos(size.X - Lock.BtnSize - 24, size.Y * 0.45 + Lock.BtnSize + 14)
    end

    -- Toque: faz o combo NA HORA em que você encosta. Se virar um arrasto, o
    -- combo é cancelado e o botão se move (se a posição não estiver travada).
    local pressInput, pressStart, btnStartX, btnStartY, dragged = nil, nil, 0, 0, false

    connect(btn.InputBegan, function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1 then
            pressInput = input
            pressStart = input.Position
            btnStartX, btnStartY = Combo.PosX, Combo.PosY
            dragged = false
            tweenProps(scale, { Scale = 0.92 }, 0.08)
            runCombo()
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
        -- com a posição travada o botão não se mexe, então tremida no dedo
        -- não conta como arrasto e o combo continua
        if not Lock.PosLocked and math.abs(dx) + math.abs(dy) > 12 then
            if not dragged then
                cancelCombo() -- era arrasto, não toque
            end
            dragged = true
        end
        if dragged then
            setComboPos(btnStartX + dx, btnStartY + dy)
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
            saveComboPos()
        end
        dragged = false
    end)

    updateComboButton()
end

do
    local okCombo, errCombo = pcall(buildComboButton)
    if not okCombo then
        warnOnce("Combo", errCombo)
    end
end

--------------------------------------------------------------------
-- Anti-Fling
--------------------------------------------------------------------
-- * Camada 1: desliga a colisão (só no seu cliente) das peças dos
--   outros jogadores, então ninguém consegue te empurrar/arremessar
--   encostando em você.
-- * Camada 2: se a sua velocidade ou giro ficar absurdo (sinal de fling),
--   zera a velocidade e volta para a última posição segura.
local AntiFling = {
    Enabled  = false,
    Parts    = {},                           -- cache das peças dos outros jogadores
    Changed  = setmetatable({}, { __mode = "k" }), -- peças que a gente desligou a colisão
    LastScan = 0,
    SafeCF   = nil,
    MaxSpeed = 600,                          -- studs/s
    MaxSpin  = 150,                          -- rad/s
}

local function antiFlingScan()
    table.clear(AntiFling.Parts)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            for _, d in ipairs(plr.Character:GetDescendants()) do
                if d:IsA("BasePart") then
                    table.insert(AntiFling.Parts, d)
                end
            end
        end
    end
end

local function antiFlingRestore()
    for part in pairs(AntiFling.Changed) do
        if part.Parent then
            pcall(function()
                part.CanCollide = true
            end)
        end
    end
    table.clear(AntiFling.Changed)
    table.clear(AntiFling.Parts)
end

local function setAntiFling(state)
    state = state and true or false
    AntiFling.Enabled  = state
    AntiFling.LastScan = 0
    AntiFling.SafeCF   = nil
    if not state then
        antiFlingRestore()
    end
end

-- Antes da física: sem colisão com os outros jogadores
loop(RunService.Stepped, "Anti-Fling (colisão)", function()
    if not AntiFling.Enabled then
        return
    end

    local now = os.clock()
    if now - AntiFling.LastScan > 0.25 then
        AntiFling.LastScan = now
        antiFlingScan()
    end

    for _, part in ipairs(AntiFling.Parts) do
        if part.Parent and part.CanCollide then
            AntiFling.Changed[part] = true
            part.CanCollide = false
        end
    end
end)

-- Depois da física: se foi arremessado, desfaz
loop(RunService.Heartbeat, "Anti-Fling (velocidade)", function()
    if not AntiFling.Enabled then
        return
    end

    local hum, root = getRig()
    if not hum or not root or hum.Health <= 0 then
        AntiFling.SafeCF = nil
        return
    end

    local speed = root.AssemblyLinearVelocity.Magnitude
    local spin  = root.AssemblyAngularVelocity.Magnitude

    local flung = speed ~= speed or spin ~= spin -- NaN
        or speed > AntiFling.MaxSpeed
        or spin > AntiFling.MaxSpin

    if flung then
        root.AssemblyLinearVelocity  = Vector3.new(0, 0, 0)
        root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
        if AntiFling.SafeCF then
            root.CFrame = AntiFling.SafeCF
        end
    else
        AntiFling.SafeCF = root.CFrame
    end
end)

--------------------------------------------------------------------
-- Desempenho (janela própria, fora da WindUI; abre ao clicar no avatar)
--------------------------------------------------------------------
-- * Janela pequena com FPS e Ping ao vivo
-- * Arrastável e só atualiza enquanto está aberta.
local Profile = {
    Gui     = nil,
    Main    = nil,
    Visible = false,
    Rows    = {},
    Time    = 0,
    Frames  = 0,
    FPS     = 0,
}

do
    local PF = {
        Bg     = Color3.fromHex("#09090c"),
        Line   = Color3.fromHex("#26262d"),
        Row    = Color3.fromHex("#14141a"),
        Text   = Color3.fromHex("#f4f4f5"),
        Muted  = Color3.fromHex("#a1a1aa"),
        Accent = Color3.fromHex("#0091ff"),
        Good   = Color3.fromHex("#22c55e"),
        Warn   = Color3.fromHex("#eab308"),
        Bad    = Color3.fromHex("#ef4444"),
    }

    local function make(class, props, parent)
        local obj = Instance.new(class)
        for key, value in pairs(props) do
            obj[key] = value
        end
        obj.Parent = parent
        return obj
    end

    local function getPing()
        local ok, value = pcall(function()
            return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue()
        end)
        if ok and type(value) == "number" then
            return floor(value + 0.5)
        end
        return nil
    end

    -- Atualiza FPS e Ping
    local function updateProfile()
        local R = Profile.Rows
        if not Profile.Gui or not R.FPS then
            return
        end

        local fps = Profile.FPS
        if fps > 0 then
            R.FPS.Text       = tostring(fps)
            R.FPS.TextColor3 = (fps >= 50 and PF.Good) or (fps >= 30 and PF.Warn) or PF.Bad
        end

        local ping = getPing()
        if ping then
            R.Ping.Text       = ping .. " ms"
            R.Ping.TextColor3 = (ping <= 80 and PF.Good) or (ping <= 150 and PF.Warn) or PF.Bad
        else
            R.Ping.Text       = "—"
            R.Ping.TextColor3 = PF.Muted
        end
    end

    local function setProfileVisible(state)
        Profile.Visible = state and true or false
        if Profile.Main then
            Profile.Main.Visible = Profile.Visible
        end
        if Profile.Visible then
            Profile.Time, Profile.Frames, Profile.FPS = 0, 0, 0
            pcall(updateProfile)
        end
    end

    local function buildProfile()
        local gui = make("ScreenGui", {
            Name           = "TSBBU_Profile",
            ResetOnSpawn   = false,
            IgnoreGuiInset = true,
            DisplayOrder   = 998,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        })

        if not mountLockGui(gui) then
            pcall(function()
                gui:Destroy()
            end)
            notify("Não consegui abrir a janela de desempenho.", "x", 3)
            return false
        end

        -- Janela compacta (cabe bem no celular)
        local width  = isMobile and 126 or 148
        local height = 74
        local cam    = Workspace.CurrentCamera
        local vp     = cam and cam.ViewportSize or Vector2.new(800, 600)

        local main = make("Frame", {
            Name                   = "Main",
            Size                   = UDim2.fromOffset(width, height),
            Position               = UDim2.fromOffset(max(8, vp.X - width - 12), max(8, vp.Y * 0.35)),
            BackgroundColor3       = PF.Bg,
            BackgroundTransparency = 0.05,
            BorderSizePixel        = 0,
            Active                 = true,
            Visible                = false,
        }, gui)
        make("UICorner", { CornerRadius = UDim.new(0, 9) }, main)
        make("UIStroke", { Color = PF.Line, Thickness = 1 }, main)

        make("TextLabel", {
            Name                   = "Title",
            BackgroundTransparency = 1,
            Position               = UDim2.fromOffset(10, 5),
            Size                   = UDim2.new(1, -36, 0, 18),
            Font                   = Enum.Font.GothamBold,
            TextSize               = 11,
            TextColor3             = PF.Accent,
            TextXAlignment         = Enum.TextXAlignment.Left,
            Text                   = "Desempenho",
        }, main)

        local close = make("TextButton", {
            Name             = "Close",
            AutoButtonColor  = false,
            Size             = UDim2.fromOffset(20, 20),
            Position         = UDim2.new(1, -26, 0, 4),
            BackgroundColor3 = PF.Row,
            BorderSizePixel  = 0,
            Font             = Enum.Font.GothamBold,
            TextSize         = 14,
            TextColor3       = PF.Muted,
            Text             = "×",
        }, main)
        make("UICorner", { CornerRadius = UDim.new(0, 5) }, close)

        -- Linha: nome à esquerda, valor à direita
        local function row(name, y)
            local frame = make("Frame", {
                Position               = UDim2.fromOffset(10, y),
                Size                   = UDim2.new(1, -20, 0, 18),
                BackgroundTransparency = 1,
            }, main)

            make("TextLabel", {
                BackgroundTransparency = 1,
                Size                   = UDim2.new(0.4, 0, 1, 0),
                Font                   = Enum.Font.Gotham,
                TextSize               = 12,
                TextColor3             = PF.Muted,
                TextXAlignment         = Enum.TextXAlignment.Left,
                Text                   = name,
            }, frame)

            return make("TextLabel", {
                BackgroundTransparency = 1,
                Position               = UDim2.new(0.4, 0, 0, 0),
                Size                   = UDim2.new(0.6, 0, 1, 0),
                Font                   = Enum.Font.GothamMedium,
                TextSize               = 12,
                TextColor3             = PF.Text,
                TextXAlignment         = Enum.TextXAlignment.Right,
                Text                   = "...",
            }, frame)
        end

        local R = Profile.Rows
        table.clear(R)
        R.FPS  = row("FPS", 28)
        R.Ping = row("Ping", 48)

        -- Arrastar segurando em qualquer parte da janela (limitado à tela)
        local dragging, moved, dragStart, startPos = false, false, nil, nil

        connect(main.InputBegan, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging  = true
                moved     = false
                dragStart = input.Position
                startPos  = main.Position
            end
        end)

        connect(UserInputService.InputChanged, function(input)
            if not dragging then
                return
            end
            if input.UserInputType == Enum.UserInputType.MouseMovement
                or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                -- só começa a mover depois de arrastar um pouquinho (não atrapalha o toque no ×)
                if not moved and delta.Magnitude < 4 then
                    return
                end
                moved = true
                local camera = Workspace.CurrentCamera
                local size   = camera and camera.ViewportSize or Vector2.new(800, 600)
                local x = clamp(startPos.X.Offset + delta.X, 0, max(0, size.X - main.AbsoluteSize.X))
                local y = clamp(startPos.Y.Offset + delta.Y, 0, max(0, size.Y - main.AbsoluteSize.Y))
                main.Position = UDim2.fromOffset(x, y)
            end
        end)

        connect(UserInputService.InputEnded, function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        connect(close.MouseButton1Click, function()
            setProfileVisible(false)
        end)

        Profile.Gui  = gui
        Profile.Main = main
        return true
    end

    -- Conta FPS e atualiza os textos 2x por segundo (só com a janela aberta)
    loop(RunService.Heartbeat, "Perfil", function(dt)
        if not Profile.Visible or not Profile.Gui then
            return
        end
        Profile.Time   = Profile.Time + dt
        Profile.Frames = Profile.Frames + 1
        if Profile.Time < 0.5 then
            return
        end
        Profile.FPS    = floor(Profile.Frames / Profile.Time + 0.5)
        Profile.Time   = 0
        Profile.Frames = 0
        updateProfile()
    end)

    -- Chamado pelo clique no avatar da janela
    toggleProfile = function()
        if not Profile.Gui then
            if not buildProfile() then
                return
            end
        end
        setProfileVisible(not Profile.Visible)
    end
end

--------------------------------------------------------------------
-- Unload (limpa tudo e fecha a janela)
--------------------------------------------------------------------
local function Cleanup()
    Ready = false

    -- desliga tudo
    ESP.Name, ESP.Distance, ESP.Health, ESP.Box, ESP.Highlight = false, false, false, false, false

    for _, conn in ipairs(Connections) do
        pcall(function()
            conn:Disconnect()
        end)
    end
    table.clear(Connections)

    pcall(clearESP)
    pcall(clearHighlight)
    pcall(setAntiFling, false)

    toggleProfile = nil
    if Profile.Gui then
        pcall(function()
            Profile.Gui:Destroy()
        end)
    end
    Profile.Gui, Profile.Main, Profile.Visible = nil, nil, false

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

    Combo.Token   = Combo.Token + 1 -- para qualquer combo em andamento
    Combo.Running = false
    if Combo.Gui then
        pcall(function()
            Combo.Gui:Destroy()
        end)
        Combo.Gui, Combo.Button, Combo.Stroke = nil, nil, nil
        Combo.Label, Combo.Sub, Combo.Scale = nil, nil, nil
    end

    -- para a detecção de soco (o hook, se existir, fica sem fazer nada)
    Learn.Listening = false
    Learn.Queue     = {}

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

-- Aba 1: Lock On ---------------------------------------------------
local LockTab = Window:Tab({
    Title = "Lock On",
    Icon  = "crosshair",
})

local ButtonSection = newSection(LockTab, "Button", "mouse-pointer-click")

ButtonSection:Toggle({
    Title = "Show Button",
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
    Title = "Lock Buttons Position",
    Flag  = "Lock_PosLocked",
    Value = false,
    Callback = function(state)
        Lock.PosLocked = state
        queueSave()
    end,
})

ButtonSection:Slider({
    Title = "Buttons Size",
    Flag  = "Lock_ButtonSize",
    Step  = 5,
    Value = { Min = 60, Max = 140, Default = 80 },
    Callback = function(value)
        local size = clamp(value, 60, 140)
        resizeLockButton(size)
        resizeComboButton(size)
        queueSave()
    end,
})

-- Aba: Combo -------------------------------------------------------
-- (dentro de pcall: se algo der errado aqui, o resto da interface carrega)
local okComboTab, errComboTab = pcall(function()
    local ComboTab = Window:Tab({
        Title = "Combo",
        Icon  = "swords",
    })

    local ComboButtonSection = newSection(ComboTab, "Button", "mouse-pointer-click")

    ComboButtonSection:Toggle({
        Title = "Show Combo Button",
        Flag  = "Combo_Show",
        Value = true,
        Callback = function(state)
            if Combo.Gui then
                Combo.Gui.Enabled = state
            end
            if not state then
                cancelCombo()
            end
            queueSave()
        end,
    })

    local ComboTimingSection = newSection(ComboTab, "Timing", "timer")

    ComboTimingSection:Slider({
        Title = "Punches Before Jump",
        Flag  = "Combo_Punches",
        Step  = 1,
        Value = { Min = 1, Max = 4, Default = 3 },
        Callback = function(value)
            Combo.Punches = clamp(floor(value + 0.5), 1, 4)
            refreshComboText()
            queueSave()
        end,
    })

    ComboTimingSection:Slider({
        Title = "Punch Delay (ms)",
        Flag  = "Combo_Delay",
        Step  = 10,
        Value = { Min = 150, Max = 600, Default = 350 },
        Callback = function(value)
            Combo.Delay = clamp(value, 150, 600) / 1000
            queueSave()
        end,
    })

    ComboTimingSection:Slider({
        Title = "Jump Punch Delay (ms)",
        Flag  = "Combo_JumpWait",
        Step  = 10,
        Value = { Min = 0, Max = 300, Default = 0 },
        Callback = function(value)
            Combo.JumpWait = clamp(value, 0, 300) / 1000
            queueSave()
        end,
    })

    -- Remote do soco: detectar / testar / apagar
    local PunchSection = newSection(ComboTab, "Punch Remote", "radar")

    PunchSection:Button({
        Title = "Detect Punch (M1)",
        Icon  = "scan",
        Callback = function()
            detectPunch()
        end,
    })

    PunchSection:Button({
        Title = "Test Punch",
        Icon  = "hand",
        Callback = function()
            task.spawn(function()
                local ok, sent = pcall(comboPunch)
                if ok and sent then
                    notify("Soco enviado.", "check", 2)
                else
                    notifyNoRemote()
                end
            end)
        end,
    })

    PunchSection:Button({
        Title = "Reset Detected",
        Icon  = "rotate-ccw",
        Callback = function()
            clearLearned()
            notify("Remote detectado apagado. Voltei pro padrão.", "check", 3)
        end,
    })
end)
if not okComboTab then
    warnOnce("Combo (aba)", errComboTab)
end

-- Aba 2: ESP -------------------------------------------------------
local ESPTab = Window:Tab({
    Title = "ESP",
    Icon  = "eye",
})

local FeaturesSection = newSection(ESPTab, "ESP", "scan-eye")

FeaturesSection:Toggle({
    Title = "Esp Name",
    Flag  = "Esp_Name",
    Value = false,
    Callback = function(state)
        setESP("Name", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Distance",
    Flag  = "Esp_Distance",
    Value = false,
    Callback = function(state)
        setESP("Distance", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Health",
    Flag  = "Esp_Health",
    Value = false,
    Callback = function(state)
        setESP("Health", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Highlight",
    Flag  = "Esp_Highlight",
    Value = false,
    Callback = function(state)
        setESP("Highlight", state)
        queueSave()
    end,
})

FeaturesSection:Toggle({
    Title = "Esp Box Corner",
    Flag  = "Esp_BoxCorner",
    Value = false,
    Callback = function(state)
        setESP("Box", state)
        queueSave()
    end,
})

local OptionsSection = newSection(ESPTab, "ESP Options", "sliders-horizontal")

OptionsSection:Slider({
    Title = "Max Distance",
    Flag  = "Esp_MaxDistance",
    Step  = 50,
    Value = { Min = 100, Max = 600, Default = 600 },
    Callback = function(value)
        ESP.MaxDistance = value
        queueSave()
    end,
})

OptionsSection:Colorpicker({
    Title   = "Esp Color",
    Flag    = "Esp_Color",
    Default = Color3.fromRGB(255, 255, 255),
    Callback = function(color)
        ESP.Color = color
        applyESPColor()
        applyHighlightColor()
        queueSave()
    end,
})

OptionsSection:Slider({
    Title = "Highlight Transparency",
    Flag  = "Esp_HighlightTransparency",
    Step  = 5,
    Value = { Min = 0, Max = 100, Default = 100 },
    Callback = function(value)
        ESP.HLAlpha = clamp(value, 0, 100) / 100
        applyHighlightAlpha()
        queueSave()
    end,
})

-- Aba 3: Misc -----------------------------------------------------
local MiscTab = Window:Tab({
    Title = "Misc",
    Icon  = "layers",
})

local ProtectionSection = newSection(MiscTab, "Protection", "shield")

ProtectionSection:Toggle({
    Title = "Anti-Fling",
    Flag  = "Misc_AntiFling",
    Value = false,
    Callback = function(state)
        setAntiFling(state)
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
    Flag  = "UI_MenuKey",
    Value = "RightShift",
    Callback = function(key)
        applyMenuKey(key)
        queueSave()
    end,
})

local ConfigSection = newSection(SettingsTab, "Configuration", "save")

ConfigSection:Button({
    Title = "Save",
    Icon  = "save",
    Callback = function()
        if not Config then
            notify("Não foi possível salvar: o sistema de configuração não está disponível.", "x", 4)
            return
        end
        local ok, result = pcall(function()
            return Config:Save()
        end)
        if ok and result ~= false then
            notify("Configurações salvas!", "check", 3)
        else
            notify("Erro ao salvar as configurações.", "x", 4)
        end
    end,
})

ConfigSection:Button({
    Title = "Unload Script",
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

-- Abre direto na aba Lock On
pcall(function()
    LockTab:Select()
end)

notify("TSB BU v" .. VERSION .. " carregado! Abra/feche o menu com a Menu Key (padrão: RightShift).", "check", 4)
