-- Script Roblox com WindUI | Abas: Main, Lock e ESP

local WindUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/Footagesus/WindUI/main/dist/main.lua"))()

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer

-- Retorna o Humanoid do personagem atual (ou nil)
local function humanoidAtual()
    local personagem = player.Character
    return personagem and personagem:FindFirstChildOfClass("Humanoid")
end

---------------- JANELA ----------------
WindUI.TransparencyValue = 0.35 -- quanto maior, mais transparente

local Window = WindUI:CreateWindow({
    Title = "Meu Script",
    Icon = "zap",
    Folder = "MeuScript",
    Size = UDim2.fromOffset(500, 350),
    Theme = "Dark",
    Transparent = true,
})

local MainTab = Window:Tab({ Title = "Main", Icon = "house" })

---------------- ABA MAIN ----------------
local velocidade -- nil = não mexe na velocidade do jogo
local campoPronto = false -- a WindUI chama o Callback sozinha ao criar a caixa
local humanoidInicial = humanoidAtual()
local velocidadeInicial = humanoidInicial and humanoidInicial.WalkSpeed or 16

local CampoVelocidade
CampoVelocidade = MainTab:Input({
    Title = "WalkSpeed",
    Desc = "Digite de 1 a 500 e confirme com Enter",
    Value = tostring(velocidadeInicial),
    Placeholder = "1 a 500",
    Callback = function(texto)
        if not campoPronto then return end
        local numero = tonumber(texto)
        if numero then
            velocidade = math.clamp(math.floor(numero + 0.5), 1, 500)
        end
        -- mostra na caixa o valor realmente aplicado
        local aplicado = tostring(velocidade or velocidadeInicial)
        if tostring(texto) ~= aplicado then
            pcall(function() CampoVelocidade:Set(aplicado) end)
        end
    end,
})
campoPronto = true

-- Mantém a velocidade, mesmo depois de renascer
pcall(function() game:GetService("RunService"):UnbindFromRenderStep("WalkSpeedMeuScript") end)
game:GetService("RunService"):BindToRenderStep("WalkSpeedMeuScript", Enum.RenderPriority.Character.Value, function()
    if not velocidade then return end
    local humanoid = humanoidAtual()
    if humanoid and humanoid.WalkSpeed ~= velocidade then
        humanoid.WalkSpeed = velocidade
    end
end)

---------------- LOCK-ON (somente Players) ----------------
local RunService = game:GetService("RunService")
local ALCANCE = 150 -- distância máxima em studs (ajustável na aba Lock)
local ALCANCE_MIN, ALCANCE_MAX = 1, 500
local alvo, marcador

-- Aba e caixa de texto do alcance do lock-on
local LockTab = Window:Tab({ Title = "Lock", Icon = "crosshair" })

local CampoAlcance
CampoAlcance = LockTab:Input({
    Title = "Alcance do lock",
    Desc = "Digite de 1 a 500 (studs) e confirme com Enter",
    Value = tostring(ALCANCE),
    Placeholder = "1 a 500",
    Callback = function(texto)
        local numero = tonumber(texto)
        if numero then
            ALCANCE = math.clamp(math.floor(numero + 0.5), ALCANCE_MIN, ALCANCE_MAX)
        end
        -- mostra na caixa o valor realmente aplicado (corrige texto inválido ou fora do limite)
        if tostring(texto) ~= tostring(ALCANCE) then
            pcall(function() CampoAlcance:Set(tostring(ALCANCE)) end)
        end
    end,
})

-- Botão fora da WindUI (apaga o antigo se executar de novo)
local pasta = (gethui and gethui()) or player:WaitForChild("PlayerGui")
local antigo = pasta:FindFirstChild("BotaoLockOn")
if antigo then antigo:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "BotaoLockOn"
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.Parent = pasta

local botao = Instance.new("TextButton")
botao.Size = UDim2.fromOffset(110, 44)
botao.Position = UDim2.new(1, -130, 0.4, 0)
botao.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
botao.TextColor3 = Color3.new(1, 1, 1)
botao.Font = Enum.Font.GothamBold
botao.TextSize = 14
botao.Text = "LOCK: OFF"
botao.BackgroundTransparency = 0.35
botao.Parent = gui
Instance.new("UICorner", botao).CornerRadius = UDim.new(0, 10)

local function parteDoAlvo(modelo)
    return modelo:FindFirstChild("HumanoidRootPart") or modelo.PrimaryPart
end

local function alvoValido(modelo, origem)
    if not modelo or not modelo.Parent or not modelo:IsA("Model") then return false end
    local jogador = Players:GetPlayerFromCharacter(modelo)
    if not jogador or jogador == player then return false end -- só outros jogadores
    local humanoid = modelo:FindFirstChildOfClass("Humanoid")
    local parte = parteDoAlvo(modelo)
    return humanoid ~= nil and humanoid.Health > 0 and parte ~= nil
        and (parte.Position - origem).Magnitude <= ALCANCE
end

local function jogadorMaisProximo(origem)
    local melhor, menor = nil, math.huge
    for _, jogador in ipairs(Players:GetPlayers()) do
        local modelo = jogador.Character
        if modelo and alvoValido(modelo, origem) then
            local distancia = (parteDoAlvo(modelo).Position - origem).Magnitude
            if distancia < menor then
                melhor, menor = modelo, distancia
            end
        end
    end
    return melhor
end

local function definirAlvo(modelo)
    if marcador then marcador:Destroy() end
    marcador = nil
    alvo = modelo
    if modelo then
        marcador = Instance.new("Highlight")
        marcador.FillTransparency = 0.7
        marcador.Adornee = modelo
        marcador.Parent = modelo
    end
    botao.Text = modelo and "LOCK: ON" or "LOCK: OFF"
end

gui.Destroying:Connect(function()
    if marcador then marcador:Destroy() end
end)

-- Arrastar o botão (mouse ou toque)
local toque, inicioToque, inicioPos, moveu

botao.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        toque, moveu = input, false
        inicioToque, inicioPos = input.Position, botao.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if not toque then return end
    local mouse = toque.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if input == toque or mouse then
        local delta = input.Position - inicioToque
        if delta.Magnitude > 8 then moveu = true end
        if moveu then
            botao.Position = UDim2.new(
                inicioPos.X.Scale, inicioPos.X.Offset + delta.X,
                inicioPos.Y.Scale, inicioPos.Y.Offset + delta.Y
            )
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input == toque or input.UserInputType == Enum.UserInputType.MouseButton1 then
        toque = nil
    end
end)

-- Clique: liga ou desliga
botao.Activated:Connect(function()
    if moveu then return end
    if alvo then
        definirAlvo(nil)
        return
    end

    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    if raiz then definirAlvo(jogadorMaisProximo(raiz.Position)) end

    if not alvo then
        botao.Text = "SEM PLAYER"
        task.delay(1, function()
            if not alvo then botao.Text = "LOCK: OFF" end
        end)
    end
end)

-- Mantém a câmera no alvo
pcall(function() RunService:UnbindFromRenderStep("LockOn") end)
RunService:BindToRenderStep("LockOn", Enum.RenderPriority.Camera.Value + 1, function()
    if not alvo then return end

    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    if not raiz or humanoid.Health <= 0 then
        definirAlvo(nil)
        return
    end

    if not alvoValido(alvo, raiz.Position) then
        definirAlvo(jogadorMaisProximo(raiz.Position)) -- passa para o próximo
        return
    end

    local camera = workspace.CurrentCamera
    camera.CFrame = CFrame.lookAt(camera.CFrame.Position, parteDoAlvo(alvo).Position)
end)

---------------- ESP (somente Players, branco) ----------------
local EspTab = Window:Tab({ Title = "ESP", Icon = "eye" })

local esp = { nome = false, vida = false, caixa = false, linha = false, chams = false }
local BRANCO = Color3.new(1, 1, 1)

local function opcaoEsp(titulo, chave)
    EspTab:Toggle({
        Title = titulo,
        Value = false,
        Callback = function(ligado) esp[chave] = ligado end,
    })
end

opcaoEsp("ESP Name", "nome")
opcaoEsp("ESP Health", "vida")
opcaoEsp("ESP Box Corner", "caixa")
opcaoEsp("ESP Line", "linha")
opcaoEsp("ESP Chams", "chams")

-- Tela onde o ESP é desenhado (apaga o antigo se executar de novo)
local espAntigo = pasta:FindFirstChild("EspControle")
if espAntigo then espAntigo:Destroy() end

local controleEsp = Instance.new("ScreenGui")
controleEsp.Name = "EspControle"
controleEsp.ResetOnSpawn = false
controleEsp.IgnoreGuiInset = true
pcall(function() controleEsp.ScreenInsets = Enum.ScreenInsets.None end)
controleEsp.Parent = pasta

local registros = {} -- [jogador] = objetos desenhados

local function novaBarra(pai)
    local barra = Instance.new("Frame")
    barra.BorderSizePixel = 0
    barra.BackgroundColor3 = BRANCO
    barra.Visible = false
    barra.Parent = pai
    return barra
end

local function posicionar(barra, x, y, largura, altura, visivel)
    barra.Position = UDim2.fromOffset(x, y)
    barra.Size = UDim2.fromOffset(largura, altura)
    barra.Visible = visivel
end

local function removerEsp(jogador)
    local r = registros[jogador]
    if not r then return end
    r.grupo:Destroy()
    if r.chams then r.chams:Destroy() end
    registros[jogador] = nil
end

local function criarEsp(jogador)
    local grupo = Instance.new("Frame")
    grupo.BackgroundTransparency = 1
    grupo.Size = UDim2.fromScale(1, 1)
    grupo.Visible = false
    grupo.Parent = controleEsp

    local function novoTexto(ancora)
        local texto = Instance.new("TextLabel")
        texto.BackgroundTransparency = 1
        texto.AnchorPoint = ancora
        texto.Size = UDim2.fromOffset(200, 12)
        texto.Font = Enum.Font.GothamBold
        texto.TextSize = 11
        texto.TextColor3 = BRANCO
        texto.TextStrokeTransparency = 0.5
        texto.Visible = false
        texto.Parent = grupo
        return texto
    end

    local nome = novoTexto(Vector2.new(0.5, 1))
    local vida = novoTexto(Vector2.new(1, 0))
    vida.TextXAlignment = Enum.TextXAlignment.Right

    local cantos = {}
    for i = 1, 8 do cantos[i] = novaBarra(grupo) end

    local linha = novaBarra(grupo)
    linha.AnchorPoint = Vector2.new(0.5, 0.5)

    local r = { grupo = grupo, nome = nome, cantos = cantos,
        vida = vida, linha = linha }
    registros[jogador] = r
    return r
end

-- Aceita também personagens sem HumanoidRootPart
local function parteDoEsp(modelo)
    return modelo:FindFirstChild("HumanoidRootPart") or modelo.PrimaryPart
        or modelo:FindFirstChild("UpperTorso") or modelo:FindFirstChild("Torso")
        or modelo:FindFirstChild("Head") or modelo:FindFirstChildWhichIsA("BasePart", true)
end

-- Devolve: apareceu? e o motivo, quando há um problema
local function desenhar(r, jogador, camera)
    local modelo = jogador.Character
    if not modelo then return false, "sem personagem" end
    local raiz = parteDoEsp(modelo)
    if not raiz then return false, "personagem não carregado (longe ou StreamingEnabled)" end
    local humanoid = modelo:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then return false, "morto" end

    local centro = raiz.Position
    if raiz.Name == "Head" then centro = centro - Vector3.new(0, 1.8, 0) end
    -- só esconde quem está atrás da câmera
    if camera:WorldToViewportPoint(centro).Z <= 0 then return false end

    local topo = camera:WorldToViewportPoint(centro + Vector3.new(0, 2.6, 0))
    local base = camera:WorldToViewportPoint(centro - Vector3.new(0, 3, 0))
    -- tamanho mínimo para não sumir de longe
    local altura = math.max(math.floor(base.Y - topo.Y), 14)
    local largura = math.max(math.floor(altura * 0.6), 9)
    local x = math.floor((topo.X + base.X) / 2 - largura / 2)
    local y = math.floor((topo.Y + base.Y) / 2 - altura / 2)
    local direita, baixo = x + largura, y + altura
    local cw = math.max(math.floor(largura * 0.25), 3)
    local ch = math.max(math.floor(altura * 0.2), 3)

    -- Box Corner: 8 traços de 1 pixel
    local c = r.cantos
    posicionar(c[1], x, y, cw, 1, esp.caixa)
    posicionar(c[2], x, y, 1, ch, esp.caixa)
    posicionar(c[3], direita - cw, y, cw, 1, esp.caixa)
    posicionar(c[4], direita - 1, y, 1, ch, esp.caixa)
    posicionar(c[5], x, baixo - 1, cw, 1, esp.caixa)
    posicionar(c[6], x, baixo - ch, 1, ch, esp.caixa)
    posicionar(c[7], direita - cw, baixo - 1, cw, 1, esp.caixa)
    posicionar(c[8], direita - 1, baixo - ch, 1, ch, esp.caixa)

    -- Health em números: atual/máxima
    if humanoid then
        r.vida.Text = math.ceil(humanoid.Health) .. "/" .. math.floor(humanoid.MaxHealth + 0.5)
        r.vida.Position = UDim2.fromOffset(x - 3, y)
    end
    r.vida.Visible = esp.vida and humanoid ~= nil

    r.nome.Text = jogador.DisplayName
    r.nome.Position = UDim2.fromOffset(x + largura / 2, y - 2)
    r.nome.Visible = esp.nome

    -- Line: do centro de baixo da tela até os pés
    local de = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y)
    local ate = Vector2.new(x + largura / 2, baixo)
    local delta, meio = ate - de, (de + ate) / 2
    posicionar(r.linha, meio.X, meio.Y, delta.Magnitude, 1, esp.linha)
    r.linha.Rotation = math.deg(math.atan2(delta.Y, delta.X))
    return true
end

-- Chams: branco transparente, visível através das paredes
local function atualizarChams(r, jogador)
    local modelo = jogador.Character
    local humanoid = modelo and modelo:FindFirstChildOfClass("Humanoid")
    local ativo = esp.chams and modelo ~= nil
        and modelo ~= alvo -- o alvo do lock mantém o marcador dele
        and not (humanoid and humanoid.Health <= 0)

    if r.chams and (not ativo or r.chams.Parent ~= modelo) then
        r.chams:Destroy()
        r.chams = nil
    end
    if ativo and not r.chams then
        local chams = Instance.new("Highlight")
        chams.FillColor = BRANCO
        chams.FillTransparency = 0.7 -- quanto maior, mais transparente
        chams.OutlineColor = BRANCO
        chams.OutlineTransparency = 0.3
        chams.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        chams.Adornee = modelo
        chams.Parent = modelo
        r.chams = chams
    end
end

local function atualizarEsp()
    if not controleEsp.Parent then return end
    local camera = workspace.CurrentCamera
    local algum = esp.nome or esp.vida or esp.caixa or esp.linha or esp.chams

    for _, jogador in ipairs(Players:GetPlayers()) do
        if jogador ~= player then
            local r = registros[jogador]
            if not r or r.grupo.Parent ~= controleEsp then
                removerEsp(jogador)
                r = criarEsp(jogador)
            end

            local visivel, motivo = false, nil
            if algum then
                -- um erro em um jogador não para o ESP dos outros
                local ok, res, por = pcall(desenhar, r, jogador, camera)
                if ok then visivel, motivo = res, por else motivo = "erro: " .. tostring(res) end
            end
            r.grupo.Visible = visivel
            pcall(atualizarChams, r, jogador)

            -- mostra o motivo no console (F9), só quando muda
            if visivel then
                r.motivo = nil
            elseif motivo and motivo ~= r.motivo then
                r.motivo = motivo
                warn("[ESP] " .. jogador.Name .. ": " .. motivo)
            end
        end
    end
end

-- Desenha depois que a câmera (e o lock) já se moveram
pcall(function() RunService:UnbindFromRenderStep("EspMeuScript") end)
RunService:BindToRenderStep("EspMeuScript", Enum.RenderPriority.Camera.Value + 3, atualizarEsp)

local conexaoSaida = Players.PlayerRemoving:Connect(removerEsp)
controleEsp.Destroying:Connect(function()
    conexaoSaida:Disconnect()
    for jogador in pairs(registros) do removerEsp(jogador) end
end)

---------------- SHIFT LOCK próprio (aba Main) ----------------
local ContextActionService = game:GetService("ContextActionService")
local OFFSET_OMBRO = 1.75 -- studs para o lado (0 = câmera no centro)

local shiftLiberado, shiftAtivo = false, false
local humanoidShift, alinhar, anexo

pcall(function() ContextActionService:UnbindAction("ShiftLockMeu") end)
pcall(function() RunService:UnbindFromRenderStep("ShiftLockMeu") end)

-- Botão na tela, igual ao do lock (dá para arrastar)
local botaoShift = botao:Clone()
botaoShift.Text = "SHIFT: OFF"
botaoShift.Position = botao.Position + UDim2.fromOffset(0, 54)
botaoShift.Visible = false
botaoShift.Parent = gui

-- Ponto branco no centro da tela
local mira = novaBarra(controleEsp)
mira.AnchorPoint = Vector2.new(0.5, 0.5)
mira.Position = UDim2.fromScale(0.5, 0.5)
mira.Size = UDim2.fromOffset(5, 5)
Instance.new("UICorner", mira).CornerRadius = UDim.new(1, 0)

local function soltarHumanoid()
    if alinhar then alinhar:Destroy() end
    if anexo then anexo:Destroy() end
    if humanoidShift then humanoidShift.AutoRotate = true end
    humanoidShift, alinhar, anexo = nil, nil, nil
end

-- Gira o personagem pela física, o que evita os trancos
local function prenderHumanoid(humanoid, raiz)
    soltarHumanoid()
    humanoidShift = humanoid
    anexo = Instance.new("Attachment")
    anexo.Parent = raiz
    alinhar = Instance.new("AlignOrientation")
    alinhar.Mode = Enum.OrientationAlignmentMode.OneAttachment
    alinhar.Attachment0 = anexo
    alinhar.RigidityEnabled = true
    alinhar.CFrame = raiz.CFrame.Rotation
    alinhar.Enabled = false
    alinhar.Parent = raiz
end

local function definirShift(ligado)
    ligado = ligado and shiftLiberado
    if ligado == shiftAtivo then return end
    shiftAtivo = ligado
    botaoShift.Text = ligado and "SHIFT: ON" or "SHIFT: OFF"
    mira.Visible = ligado
    if not ligado then
        soltarHumanoid()
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
        UserInputService.MouseIconEnabled = true
    end
end

botaoShift.Destroying:Connect(function() definirShift(false) end)

local toqueShift, inicioShift, posShift, arrastouShift
botaoShift.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        toqueShift, arrastouShift = input, false
        inicioShift, posShift = input.Position, botaoShift.Position
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if not toqueShift then return end
    local mouse = toqueShift.UserInputType == Enum.UserInputType.MouseButton1
        and input.UserInputType == Enum.UserInputType.MouseMovement
    if input == toqueShift or mouse then
        local delta = input.Position - inicioShift
        if delta.Magnitude > 8 then arrastouShift = true end
        if arrastouShift then
            botaoShift.Position = posShift + UDim2.fromOffset(delta.X, delta.Y)
        end
    end
end)

UserInputService.InputEnded:Connect(function(input)
    if input == toqueShift or input.UserInputType == Enum.UserInputType.MouseButton1 then
        toqueShift = nil
    end
end)

botaoShift.Activated:Connect(function()
    if not arrastouShift then definirShift(not shiftAtivo) end
end)

MainTab:Toggle({
    Title = "Shift Lock",
    Desc = "Mostra o botão SHIFT (no PC: Shift esquerdo)",
    Value = false,
    Callback = function(ligado)
        shiftLiberado = ligado
        botaoShift.Visible = ligado
        if ligado then
            -- prioridade alta: o Shift do servidor não liga junto
            ContextActionService:BindActionAtPriority("ShiftLockMeu", function(_, estado)
                if estado == Enum.UserInputState.Begin then definirShift(not shiftAtivo) end
                return Enum.ContextActionResult.Sink
            end, false, Enum.ContextActionPriority.High.Value + 1, Enum.KeyCode.LeftShift)
        else
            definirShift(false)
            ContextActionService:UnbindAction("ShiftLockMeu")
        end
    end,
})

-- Roda depois da câmera e do lock on
RunService:BindToRenderStep("ShiftLockMeu", Enum.RenderPriority.Camera.Value + 2, function()
    if not shiftAtivo then return end
    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    local camera = workspace.CurrentCamera
    if not raiz or humanoid.Health <= 0 then return end
    if camera.CameraType == Enum.CameraType.Scriptable then -- cena do jogo
        if alinhar then alinhar.Enabled = false end
        return
    end

    if humanoid ~= humanoidShift or not alinhar or alinhar.Parent ~= raiz then
        prenderHumanoid(humanoid, raiz) -- primeira vez ou renasceu
    end

    if UserInputService.MouseEnabled then
        UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
        UserInputService.MouseIconEnabled = false
    end

    local parteAlvo = alvo and parteDoAlvo(alvo)

    -- câmera ao lado do ombro, sem depender de como o personagem está virado
    if (camera.CFrame.Position - camera.Focus.Position).Magnitude > 1.5 then -- fora da 1ª pessoa
        local posicao = camera.CFrame.Position + camera.CFrame.RightVector * OFFSET_OMBRO
        if parteAlvo then
            camera.CFrame = CFrame.lookAt(posicao, parteAlvo.Position)
        else
            camera.CFrame = camera.CFrame.Rotation + posicao
        end
    end

    -- não gira caído, sentado ou preso por um golpe
    local estado = humanoid:GetState()
    if humanoid.PlatformStand or humanoid.Sit or raiz.Anchored
        or estado == Enum.HumanoidStateType.Physics
        or estado == Enum.HumanoidStateType.Ragdoll
        or estado == Enum.HumanoidStateType.FallingDown then
        alinhar.Enabled = false
        return
    end

    -- com lock on, encara o alvo; sem lock, segue a câmera
    local direcao = parteAlvo and (parteAlvo.Position - raiz.Position) or camera.CFrame.LookVector
    direcao = Vector3.new(direcao.X, 0, direcao.Z)

    humanoid.AutoRotate = false
    -- colado no alvo, mantém a direção para não ficar girando
    if direcao.Magnitude > (parteAlvo and 1.5 or 0.05) then
        alinhar.CFrame = CFrame.lookAt(Vector3.zero, direcao)
    end
    alinhar.Enabled = true
end)

MainTab:Select()
