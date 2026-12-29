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
local Window = WindUI:CreateWindow({
    Title = "Meu Script",
    Icon = "zap",
    Folder = "MeuScript",
    Size = UDim2.fromOffset(500, 350),
    Theme = "Dark",
})

local MainTab = Window:Tab({ Title = "Main", Icon = "house" })

---------------- ABA MAIN ----------------
-- (vazia por enquanto)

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

---------------- ESP (somente Players) ----------------
local EspTab = Window:Tab({ Title = "ESP", Icon = "eye" })

local esp = {
    ativo = false,
    contorno = true,
    nome = true,
    distancia = true,
    vida = true,
    ignorarTime = false,
    cor = Color3.fromRGB(0, 255, 120),
}

local function opcaoEsp(titulo, chave)
    EspTab:Toggle({
        Title = titulo,
        Value = esp[chave],
        Callback = function(ligado) esp[chave] = ligado end,
    })
end

opcaoEsp("Ativar ESP", "ativo")
opcaoEsp("Contorno", "contorno")
opcaoEsp("Nome", "nome")
opcaoEsp("Distância", "distancia")
opcaoEsp("Vida", "vida")
opcaoEsp("Ignorar meu time", "ignorarTime")

EspTab:Colorpicker({
    Title = "Cor do ESP",
    Default = esp.cor,
    Callback = function(cor) esp.cor = cor end,
})

-- Controle para apagar o ESP antigo se executar de novo
local espAntigo = pasta:FindFirstChild("EspControle")
if espAntigo then espAntigo:Destroy() end

local controleEsp = Instance.new("ScreenGui")
controleEsp.Name = "EspControle"
controleEsp.ResetOnSpawn = false
controleEsp.Parent = pasta

local registros = {} -- [jogador] = { modelo, destaque, letreiro, texto }

local function removerEsp(jogador)
    local r = registros[jogador]
    if not r then return end
    r.destaque:Destroy()
    r.letreiro:Destroy()
    registros[jogador] = nil
end

local function criarEsp(jogador, modelo)
    local destaque = Instance.new("Highlight")
    destaque.Adornee = modelo
    destaque.FillTransparency = 0.75
    destaque.Parent = modelo

    local letreiro = Instance.new("BillboardGui")
    letreiro.Size = UDim2.fromOffset(200, 36)
    letreiro.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
    letreiro.AlwaysOnTop = true
    letreiro.ResetOnSpawn = false
    letreiro.Parent = pasta

    local texto = Instance.new("TextLabel")
    texto.Size = UDim2.fromScale(1, 1)
    texto.BackgroundTransparency = 1
    texto.Font = Enum.Font.GothamBold
    texto.TextSize = 13
    texto.TextStrokeTransparency = 0.3
    texto.Parent = letreiro

    local r = { modelo = modelo, destaque = destaque, letreiro = letreiro, texto = texto }
    registros[jogador] = r
    return r
end

local function atualizarEsp()
    local humanoid = humanoidAtual()
    local raiz = humanoid and humanoid.RootPart
    local origem = raiz and raiz.Position or workspace.CurrentCamera.CFrame.Position

    for _, jogador in ipairs(Players:GetPlayers()) do
        if jogador ~= player then
            local modelo = jogador.Character
            local hum = modelo and modelo:FindFirstChildOfClass("Humanoid")
            local parte = modelo and parteDoAlvo(modelo)
            local mesmoTime = jogador.Team ~= nil and jogador.Team == player.Team

            if esp.ativo and hum and hum.Health > 0 and parte
                and not (esp.ignorarTime and mesmoTime) then
                local r = registros[jogador]
                -- recria depois de respawn
                if not r or r.modelo ~= modelo or r.destaque.Parent ~= modelo
                    or r.letreiro.Parent ~= pasta then
                    removerEsp(jogador)
                    r = criarEsp(jogador, modelo)
                end

                -- o alvo do lock mantém o marcador dele
                r.destaque.Enabled = esp.contorno and modelo ~= alvo
                r.destaque.FillColor = esp.cor
                r.destaque.OutlineColor = esp.cor

                local linhas, info = {}, {}
                if esp.nome then table.insert(linhas, jogador.DisplayName) end
                if esp.distancia then
                    table.insert(info, math.floor((parte.Position - origem).Magnitude) .. " studs")
                end
                if esp.vida then table.insert(info, math.ceil(hum.Health) .. " HP") end
                if #info > 0 then table.insert(linhas, table.concat(info, " | ")) end

                r.letreiro.Adornee = parte
                r.texto.TextColor3 = esp.cor
                r.texto.Text = table.concat(linhas, "\n")
            else
                removerEsp(jogador)
            end
        end
    end
end

local espera = 0
local conexaoEsp = RunService.Heartbeat:Connect(function(dt)
    espera = espera + dt
    if espera < 0.1 then return end -- atualiza 10x por segundo
    espera = 0
    atualizarEsp()
end)

local conexaoSaida = Players.PlayerRemoving:Connect(removerEsp)

controleEsp.Destroying:Connect(function()
    conexaoEsp:Disconnect()
    conexaoSaida:Disconnect()
    for jogador in pairs(registros) do removerEsp(jogador) end
end)

MainTab:Select()
