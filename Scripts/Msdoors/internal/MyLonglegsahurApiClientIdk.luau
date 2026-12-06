local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RbxAnalytics = game:GetService("RbxAnalyticsService")

local LocalPlayer = Players.LocalPlayer or Players.PlayerAdded:Wait()

local BASE_URL = "https://msrpc.msdoors-gg.workers.dev"
local API = BASE_URL .. "/api/v1/discord"
local WS_URL = "wss://msrpc.msdoors-gg.workers.dev/api/v1/discord/ws"
local LOGIN_PREFIX = API .. "/login?p="
local FILE_DIR = "msdoors/discord"
local FILE_SESSION = FILE_DIR .. "/session.json"
local LYRICS_DIR = FILE_DIR .. "/lyrics"
local VERSION = "1.7.0"
local RPC_START = DateTime.now().UnixTimestampMillis
local RPC_INSTANCE = (HttpService:GenerateGUID(false):gsub("%-", ""))

local ENV = (getgenv and getgenv()) or shared

if type(ENV.msdoorsRPC) == "table" and type(ENV.msdoorsRPC.createRPC) == "function" then
    return ENV.msdoorsRPC
end

local DEBUG = false

local function short(s, n)
    s = tostring(s == nil and "nil" or s)
    n = n or 400
    if #s > n then
        return s:sub(1, n) .. "...(+" .. (#s - n) .. ")"
    end
    return s
end

local function maskPath(path)
    return (tostring(path):gsub("token=([%w_%-]+)", function(t)
        return "token=" .. t:sub(1, 6) .. "...(" .. #t .. ")"
    end))
end

local function dbg(tag, ...)
    if not DEBUG then return end
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        parts[#parts + 1] = tostring(v == nil and "nil" or v)
    end
    print("[msdoors RPC] " .. tostring(tag) .. ": " .. table.concat(parts, " | "))
end

local DEFAULTS = {
    AUTO_CHECK_DC = true,
    AUTO_PRESENCE = true,
    AUTO_COPY_LINK = true,
    USE_WEBSOCKET = true,
    NOTIFY = true,
    NOTIFY_STYLE = "Linoria",
    LINK_TIMEOUT = 600,
    POLL_INTERVAL = 3,
    PRESENCE_POLL = 3,
    RECONNECT_MAX = 5,
    RPC_KEEPALIVE = 8,
    RPC_DEBOUNCE = 1,
}

local RANGES = {
    LINK_TIMEOUT = { 60, 900 },
    POLL_INTERVAL = { 3, 30 },
    PRESENCE_POLL = { 3, 30 },
    RECONNECT_MAX = { 1, 20 },
    RPC_KEEPALIVE = { 5, 15 },
    RPC_DEBOUNCE = { 1, 10 },
}

local LIMITS = {
    session_start = { max = 3, window = 60 },
    session_result = { max = 25, window = 60 },
    verify = { max = 6, window = 30 },
    presence = { max = 25, window = 60 },
    lyrics = { max = 10, window = 60 },
    rpc_set = { max = 20, window = 60 },
    rpc_keep = { max = 20, window = 60 },
}

local function fromEnv(getter)
    local ok, value = pcall(getter)
    if ok and value ~= nil then return value end
    return nil
end

local function pickFunction(getters)
    for _, get in ipairs(getters) do
        local f = fromEnv(get)
        if type(f) == "function" then return f end
    end
    return nil
end

local function pickRequest()
    return pickFunction({
        function() return ENV.request end,
        function() return ENV.http_request end,
        function() return ENV.httprequest end,
        function() return ENV.syn and ENV.syn.request end,
        function() return ENV.http and ENV.http.request end,
        function() return ENV.fluxus and ENV.fluxus.request end,
        function() return request end,
        function() return http_request end,
        function() return syn and syn.request end,
        function() return http and http.request end,
        function() return fluxus and fluxus.request end,
    })
end

local function pickWebSocket()
    return pickFunction({
        function() return ENV.syn and ENV.syn.websocket and ENV.syn.websocket.connect end,
        function() return ENV.WebSocket and ENV.WebSocket.connect end,
        function() return ENV.Websocket and ENV.Websocket.connect end,
        function() return syn and syn.websocket and syn.websocket.connect end,
        function() return WebSocket and WebSocket.connect end,
        function() return Websocket and Websocket.connect end,
    })
end

local function pickClipboard()
    return pickFunction({
        function() return ENV.setclipboard end,
        function() return ENV.syn and ENV.syn.write_clipboard end,
        function() return setclipboard end,
        function() return syn and syn.write_clipboard end,
    })
end

local MHTTP = ENV.mhttp
if type(MHTTP) ~= "table" then
    MHTTP = {}
    ENV.mhttp = MHTTP
end
if type(MHTTP.request) ~= "function" then
    MHTTP.request = pickRequest()
end
if type(MHTTP.websocket) ~= "function" then
    MHTTP.websocket = pickWebSocket()
end
if type(MHTTP.setclipboard) ~= "function" then
    MHTTP.setclipboard = pickClipboard()
end

local REQUEST = MHTTP.request
local WEBSOCKET = MHTTP.websocket
local SETCLIP = MHTTP.setclipboard

dbg("init", "version=" .. VERSION, "request=" .. tostring(type(REQUEST) == "function"),
    "websocket=" .. tostring(type(WEBSOCKET) == "function"),
    "clipboard=" .. tostring(type(SETCLIP) == "function"))

local function integrityCheck()
    if type(REQUEST) ~= "function" then
        return false, "Nenhum método de requisição disponível neste executor."
    end
    if ENV.mhttp ~= MHTTP or MHTTP.request ~= REQUEST then
        return false, "Tabela de requisições alterada. Operação cancelada."
    end
    if WEBSOCKET and MHTTP.websocket ~= WEBSOCKET then
        return false, "WebSocket alterado. Operação cancelada."
    end
    return true
end

local function getHwid()
    local ok, value = pcall(function()
        if typeof(gethwid) == "function" then
            return gethwid()
        end
        return RbxAnalytics:GetClientId()
    end)
    return ok and tostring(value) or ""
end

local HWID = getHwid()

local function userId()
    return tostring(LocalPlayer.UserId)
end

local function deviceQuery()
    return "&hwid=" .. HttpService:UrlEncode(HWID) .. "&id=" .. userId()
end

local function validToken(t)
    return type(t) == "string" and #t == 43 and t:match("^[%w_%-]+$") ~= nil
end

local hits = {}
local function allow(name)
    local rule = LIMITS[name]
    if not rule then return true end
    local now = tick()
    local list = {}
    for _, t in ipairs(hits[name] or {}) do
        if now - t < rule.window then
            table.insert(list, t)
        end
    end
    if #list >= rule.max then
        hits[name] = list
        return false, math.ceil(rule.window - (now - list[1]))
    end
    table.insert(list, now)
    hits[name] = list
    return true
end

local function apiRequest(method, path, body, limitName)
    local okLimit, wait = allow(limitName)
    if not okLimit then
        dbg("API bloqueada", method, maskPath(path), "aguarde " .. tostring(wait) .. "s")
        return nil, ("Muitas tentativas. Aguarde %d s."):format(math.ceil(wait or 1))
    end

    local okInt, why = integrityCheck()
    if not okInt then
        dbg("API integridade", why)
        return nil, why
    end

    local ok, res = pcall(REQUEST, {
        Url = API .. path,
        Method = method,
        Headers = { ["Content-Type"] = "application/json" },
        Body = body and HttpService:JSONEncode(body) or nil,
    })
    if not ok then
        dbg("API erro de rede", method, maskPath(path), tostring(res))
        return nil, "Erro na requisição: " .. tostring(res)
    end
    if type(res) ~= "table" then
        dbg("API resposta não-tabela", method, maskPath(path), type(res))
        return nil, "Erro na requisição: o executor não devolveu resposta."
    end

    local code = tonumber(res.StatusCode or res.status_code or res.status) or 0
    dbg("API", method, maskPath(path), "HTTP " .. code, short(res.Body, 600))

    local okDecode, data = pcall(HttpService.JSONDecode, HttpService, tostring(res.Body or ""))
    if not okDecode or type(data) ~= "table" then
        dbg("API JSON inválido", method, maskPath(path), "HTTP " .. code)
        return nil, ("Resposta inválida do servidor (HTTP %d)."):format(code)
    end
    return data, nil
end

local function fsOk()
    return typeof(isfile) == "function" and typeof(isfolder) == "function"
        and typeof(makefolder) == "function" and typeof(writefile) == "function"
        and typeof(readfile) == "function"
end

local function mixBits(x)
    if x == 0 then x = 0x2545F491 end
    x = bit32.bxor(x, bit32.lshift(x, 13))
    x = bit32.bxor(x, bit32.rshift(x, 17))
    x = bit32.bxor(x, bit32.lshift(x, 5))
    return x
end

local function hash32(str, seed)
    local h = seed % 4294967296
    for i = 1, #str do
        h = bit32.band(h * 33 + string.byte(str, i), 0xFFFFFFFF)
    end
    h = mixBits(h)
    return mixBits(h)
end

local function macTag(uid, data)
    return string.format("%08x%08x",
        hash32(uid .. "#" .. data, 0x9E3779B9),
        hash32(data .. "#" .. uid, 0x7F4A7C15))
end

local function keystream(uid, nonce, len)
    local st = hash32(uid .. "|" .. nonce, 0x6D2B79F5)
    local out = {}
    for i = 1, len do
        st = mixBits(st)
        out[i] = bit32.band(st, 0xFF)
    end
    return out
end

local function encryptToken(plain, uid)
    local nonce = (HttpService:GenerateGUID(false):gsub("%-", ""))
    local ks = keystream(uid, nonce, #plain)
    local hex = {}
    for i = 1, #plain do
        hex[i] = string.format("%02x", bit32.bxor(string.byte(plain, i), ks[i]))
    end
    local cipherHex = table.concat(hex)
    return "v1:" .. nonce .. ":" .. cipherHex .. ":" .. macTag(uid, nonce .. cipherHex)
end

local function decryptToken(blob, uid)
    if type(blob) ~= "string" then return nil end
    local nonce, cipherHex, tag = blob:match("^v1:(%x+):(%x*):(%x+)$")
    if not nonce or #nonce ~= 32 or #cipherHex % 2 ~= 0 then return nil end
    if macTag(uid, nonce .. cipherHex) ~= tag then return nil end
    local len = #cipherHex // 2
    local ks = keystream(uid, nonce, len)
    local chars = {}
    for i = 1, len do
        local b = tonumber(cipherHex:sub(i * 2 - 1, i * 2), 16)
        chars[i] = string.char(bit32.bxor(b, ks[i]))
    end
    return table.concat(chars)
end

local function saveSession(token)
    if not fsOk() then return end
    pcall(function()
        if not isfolder("msdoors") then makefolder("msdoors") end
        if not isfolder(FILE_DIR) then makefolder(FILE_DIR) end
        writefile(FILE_SESSION, HttpService:JSONEncode({
            v = 1,
            enc = encryptToken(token, userId()),
        }))
    end)
end

local function loadSession()
    if not fsOk() then return nil end
    local ok, token, legacy = pcall(function()
        if not isfile(FILE_SESSION) then return nil end
        local data = HttpService:JSONDecode(readfile(FILE_SESSION))
        if type(data) ~= "table" then return nil end
        if data.enc then
            return decryptToken(data.enc, userId()), false
        end
        if data.token then
            return data.token, true
        end
        return nil
    end)
    if not ok or not validToken(token) then
        dbg("sessão", "nenhuma sessão válida salva")
        return nil
    end
    dbg("sessão", "token carregado do disco", short(token, 6) .. "...")
    if legacy then saveSession(token) end
    return token
end

local function clearSession()
    if not fsOk() or typeof(delfile) ~= "function" then return end
    pcall(function()
        if isfile(FILE_SESSION) then delfile(FILE_SESSION) end
    end)
end

local RPC = {}
RPC.__index = RPC
RPC.Version = VERSION

local function emit(self, name, ...)
    dbg("evento", name)
    for _, f in ipairs(self._events[name] or {}) do
        task.spawn(f, ...)
    end
end

local function setStatus(self, msg, kind, quiet)
    self.status = msg
    dbg("status", tostring(kind), msg)
    emit(self, "status", msg, kind, quiet == true)
    if not quiet and self.Config.NOTIFY and typeof(shared.notify) == "function" then
        pcall(shared.notify, {
            Title = "Discord",
            Description = msg,
            Duration = 4,
            NotifyStyle = self.Config.NOTIFY_STYLE,
        })
    end
end

local function pollLogin(self, gen, p)
    task.spawn(function()
        local started = tick()
        while self._loginGen == gen and tick() - started < self.Config.LINK_TIMEOUT do
            task.wait(self.Config.POLL_INTERVAL)
            if self._loginGen ~= gen then return end

            local r = apiRequest("GET", "/session/result?p=" .. HttpService:UrlEncode(p), nil, "session_result")
            dbg("poll login", "ready=" .. tostring(r and r.ready), "success=" .. tostring(r and r.success))
            if r and r.success and r.ready then
                if not validToken(r.token) then
                    dbg("poll login", "token inválido", short(r.token, 60))
                    setStatus(self, "Token inválido recebido. Gere um novo link.", "error")
                    return
                end
                self.token = r.token
                saveSession(r.token)
                dbg("login", "token recebido", short(r.token, 6) .. "...")
                setStatus(self, "Login concluído. Verificando...", "success")
                self:VERIFY()
                return
            end
        end
        if self._loginGen == gen and not self.username then
            setStatus(self, "Tempo esgotado. Gere um novo link.", "error")
        end
    end)
end

function RPC:GENLOGIN()
    if #HWID < 8 then
        setStatus(self, "HWID indisponível neste executor.", "error")
        return nil, "HWID indisponível."
    end

    local data, err = apiRequest("POST", "/session/start", {
        hwid = HWID,
        id = userId(),
        job = game.JobId,
        ts = DateTime.now().UnixTimestampMillis,
    }, "session_start")

    if not data then
        setStatus(self, err or "Falha ao gerar o link.", "error")
        return nil, err
    end

    dbg("link gerado", "success=" .. tostring(data.success), "p=" .. tostring(data.p), "link=" .. tostring(data.link))

    if not data.success or type(data.p) ~= "string" or data.link ~= LOGIN_PREFIX .. data.p then
        local msg = data.message or "Resposta inválida do servidor."
        dbg("link inválido", "esperado=" .. LOGIN_PREFIX .. tostring(data.p), "recebido=" .. tostring(data.link))
        setStatus(self, msg, "error")
        return nil, msg
    end

    self._loginGen = self._loginGen + 1
    local gen = self._loginGen

    if self.Config.AUTO_COPY_LINK and SETCLIP then
        pcall(SETCLIP, data.link)
    end

    setStatus(self, "Link gerado. Abra no navegador e faça login com o Discord.", "info")
    emit(self, "link", data.link)
    pollLogin(self, gen, data.p)
    return data.link, data.p
end

function RPC:VERIFY(quiet)
    if not self.token then
        setStatus(self, "Conecte sua conta primeiro.", "error", quiet)
        return false, "no_session"
    end

    local data, err = apiRequest("POST", "/verify", {
        token = self.token,
        hwid = HWID,
        id = userId(),
    }, "verify")

    if not data then
        setStatus(self, err or "Falha na verificação.", "error", quiet)
        return false, err
    end

    dbg("verify", "success=" .. tostring(data.success), "username=" .. tostring(data.username),
        "relogin=" .. tostring(data.relogin), "message=" .. tostring(data.message))

    if data.success and type(data.username) == "string" then
        self._loginGen = self._loginGen + 1
        self.username = data.username
        setStatus(self, "Conectado como " .. data.username, "success", quiet)
        emit(self, "login", { username = data.username, hwid = HWID })
        if self.Config.AUTO_PRESENCE then
            self:STARTPRESENCE()
        end
        return true, data.username
    end

    if data.relogin then
        self:LOGOUT(true)
    end
    local msg = data.message or "Falha na verificação."
    setStatus(self, msg, "error", quiet)
    return false, msg
end

local function lyricsPath(key)
    return LYRICS_DIR .. "/" .. key .. ".json"
end

local function readLyricsCache(key)
    if not fsOk() then return nil end
    local ok, data = pcall(function()
        if not isfile(lyricsPath(key)) then return nil end
        return HttpService:JSONDecode(readfile(lyricsPath(key)))
    end)
    if ok and type(data) == "table" then return data end
    return nil
end

local function writeLyricsCache(key, data)
    if not fsOk() then return end
    pcall(function()
        if not isfolder("msdoors") then makefolder("msdoors") end
        if not isfolder(FILE_DIR) then makefolder(FILE_DIR) end
        if not isfolder(LYRICS_DIR) then makefolder(LYRICS_DIR) end
        writefile(lyricsPath(key), HttpService:JSONEncode(data))
    end)
end

local function deleteLyricsFile(key)
    if not key or key == "" or typeof(delfile) ~= "function" or not fsOk() then return end
    pcall(function()
        if isfile(lyricsPath(key)) then delfile(lyricsPath(key)) end
    end)
end

local function clearLyricsCache()
    if not fsOk() or typeof(delfile) ~= "function" then return end
    pcall(function()
        if not isfolder(LYRICS_DIR) then return end
        for _, path in ipairs(listfiles(LYRICS_DIR)) do
            delfile(path)
        end
    end)
end

local loadLyrics

local function scheduleLyricsRetry(self, key)
    dbg("letra", "nova tentativa em 15s", key)
    task.delay(15, function()
        if self._lyricsKey == nil and self.lastPresence and self.lastPresence.key == key and self.token then
            loadLyrics(self, key)
        end
    end)
end

local function describeLyrics(synced, plain)
    local first = ""
    if type(synced) == "string" and synced ~= "" then
        first = synced:match("[^\n]+") or ""
    end
    return "synced=" .. #(synced or "") .. " chars", "plain=" .. #(plain or "") .. " chars", "primeira=" .. short(first, 120)
end

loadLyrics = function(self, key)
    if key == "" or self._lyricsKey == key then return end
    deleteLyricsFile(self._lyricsKey)
    self._lyricsKey = key

    local cached = readLyricsCache(key)
    if cached then
        if (cached.synced or "") ~= "" then
            dbg("letra cache", "key=" .. key, describeLyrics(cached.synced, cached.plain))
            emit(self, "lyrics", { key = key, synced = cached.synced, plain = cached.plain or "" })
            return
        end
        deleteLyricsFile(key)
    end

    dbg("letra requisição", "key=" .. key)

    task.spawn(function()
        local path = "/lyrics?token=" .. HttpService:UrlEncode(self.token or "") .. deviceQuery()
        local r = apiRequest("GET", path, nil, "lyrics")
        if self._lyricsKey ~= key then return end

        if not r or not r.success or r.retry then
            dbg("letra falhou", "key=" .. key, "success=" .. tostring(r and r.success), "retry=" .. tostring(r and r.retry))
            self._lyricsKey = nil
            scheduleLyricsRetry(self, key)
            return
        end

        local l = r.lyrics
        if type(l) ~= "table" or (l.synced or "") == "" then
            dbg("letra vazia", "key=" .. key, "plain=" .. tostring(type(l) == "table" and #(l.plain or "") or 0))
            emit(self, "lyrics", { key = key, synced = "", plain = (type(l) == "table" and l.plain) or "" })
            return
        end

        dbg("letra recebida", "key=" .. key, describeLyrics(l.synced, l.plain))
        writeLyricsCache(key, { synced = l.synced, plain = l.plain or "" })
        emit(self, "lyrics", { key = key, synced = l.synced, plain = l.plain or "" })
    end)
end

local function handlePresence(self, data)
    local info = {
        listening = data.listening == true,
        playing = data.playing ~= false,
        title = type(data.title) == "string" and data.title or "",
        artist = type(data.artist) == "string" and data.artist or "",
        cover = type(data.cover) == "string" and data.cover or nil,
        key = type(data.key) == "string" and data.key or "",
        startMs = tonumber(data.start),
        endMs = tonumber(data["end"]),
    }
    info.duration = (info.startMs and info.endMs) and (info.endMs - info.startMs) / 1000 or 0
    info.position = info.startMs and math.max(0, (DateTime.now().UnixTimestampMillis - info.startMs) / 1000) or nil

    dbg("presença recebida",
        "listening=" .. tostring(info.listening),
        "playing=" .. tostring(info.playing),
        "title=" .. info.title,
        "artist=" .. info.artist,
        "key=" .. info.key,
        "cover=" .. tostring(info.cover),
        "start=" .. tostring(data.start),
        "end=" .. tostring(data["end"]),
        "duration=" .. string.format("%.2f", info.duration),
        "position=" .. (info.position and string.format("%.2f", info.position) or "nil"),
        "campos=" .. (function()
            local ks = {}
            for k in pairs(data) do ks[#ks + 1] = tostring(k) end
            table.sort(ks)
            return table.concat(ks, ",")
        end)()
    )

    self.lastPresence = info
    emit(self, "presence", info)
    if info.listening then
        loadLyrics(self, info.key)
    end
end

local function runSocket(self, gen)
    local okInt, why = integrityCheck()
    if not okInt then
        setStatus(self, why, "error")
        return false
    end
    if not WEBSOCKET then return false end

    local url = WS_URL
        .. "?token=" .. HttpService:UrlEncode(self.token)
        .. deviceQuery()

    local ok, ws = pcall(WEBSOCKET, url)
    if not ok or not ws then
        dbg("websocket", "falha ao conectar", tostring(ws))
        return false
    end
    dbg("websocket", "conectado", maskPath(WS_URL))

    self.socket = ws
    local closed = false
    local started = tick()

    local c1 = ws.OnMessage:Connect(function(msg)
        dbg("WS mensagem", short(msg, 800))
        local okj, data = pcall(HttpService.JSONDecode, HttpService, msg)
        if okj and type(data) == "table" and data.type == "presence" then
            handlePresence(self, data)
        end
    end)
    local c2 = ws.OnClose:Connect(function()
        dbg("websocket", "fechado")
        closed = true
    end)

    while not closed and self._presenceOn and self._presenceGen == gen do
        task.wait(0.5)
    end

    c1:Disconnect()
    c2:Disconnect()
    pcall(function() ws:Close() end)
    self.socket = nil

    return (tick() - started) > 5
end

local function pollPresence(self)
    local path = "/presence?token=" .. HttpService:UrlEncode(self.token) .. deviceQuery()
    local r = apiRequest("GET", path, nil, "presence")
    if not r then return "retry" end
    if r.relogin then
        self:LOGOUT(true)
        setStatus(self, "Sessão expirada. Conecte novamente.", "error")
        return "stop"
    end
    if not r.success then return "retry" end
    handlePresence(self, r)
    return "ok"
end

local function presenceLoop(self, gen)
    local fails = 0
    while self._presenceOn and self._presenceGen == gen and self.token do
        local wait
        if WEBSOCKET and self.Config.USE_WEBSOCKET then
            fails = runSocket(self, gen) and 0 or fails + 1
            wait = 1
        else
            local res = pollPresence(self)
            if res == "stop" then break end
            fails = (res == "retry") and fails + 1 or 0
            wait = self.Config.PRESENCE_POLL
        end

        if fails >= self.Config.RECONNECT_MAX then
            dbg("presença", "feed indisponível após " .. fails .. " falhas")
            setStatus(self, "Feed de presença indisponível.", "error")
            break
        end
        if fails > 0 then wait = 3 end
        task.wait(wait)
    end
    if self._presenceGen == gen then
        self._presenceOn = false
    end
    dbg("presença", "loop encerrado")
end

function RPC:STARTPRESENCE()
    if not self.token then return false, "no_session" end
    if self._presenceOn then return true end
    self._presenceOn = true
    self._presenceGen = self._presenceGen + 1
    dbg("presença", "iniciando", self.Config.USE_WEBSOCKET and WEBSOCKET and "modo websocket" or "modo polling")
    task.spawn(presenceLoop, self, self._presenceGen)
    return true
end

function RPC:STOPPRESENCE()
    self._presenceOn = false
    self._presenceGen = self._presenceGen + 1
    if self.socket then
        pcall(function() self.socket:Close() end)
        self.socket = nil
    end
    return true
end

function RPC:LOGOUT(silent)
    self:STOPPRESENCE()
    self:ClearPresence(true)
    self._loginGen = self._loginGen + 1
    deleteLyricsFile(self._lyricsKey)
    self._lyricsKey = nil
    self.token = nil
    self.username = nil
    self.lastPresence = nil
    clearSession()
    clearLyricsCache()
    dbg("logout", silent and "silencioso" or "normal")
    if not silent then
        setStatus(self, "Desconectado.", "info")
    end
    emit(self, "logout")
    return true
end

local RPC_DEFAULT = {
    name = "msdoors",
    status = "online",
    type = 0,
    largeImg = "game",
    smallImg = "https://raw.githubusercontent.com/Msdoors/Msdoors.gg/refs/heads/main/imagens/web/favcon-no.png",
    large_text = "Using msdoors client",
    small_text = "msdoors by rhyan57",
    button1 = "Get msdoors",
    button1link = "https://discord.gg/msdoors-by-rhyan57-1287154746045628426",
}

local RPC_FIELDS = {
    name = true, details = true, state = true, large_text = true, small_text = true,
    largeImg = true, smallImg = true, button1 = true, button2 = true,
    button1link = true, button2link = true, status = true, type = true,
    timestampsStart = true, timestampsEnd = true, universeId = true,
}

local RPC_STRING_MAX = {
    name = 128, details = 128, state = 128, large_text = 128, small_text = 128,
    button1 = 32, button2 = 32, button1link = 512, button2link = 512,
    largeImg = 600, smallImg = 600,
}

local RPC_STATUS = { online = true, idle = true, dnd = true }
local RPC_TYPES = { [0] = true, [2] = true, [3] = true, [5] = true }
local RPC_STAMPS = { timestampsStart = true, timestampsEnd = true }

local function rpcStamp(v)
    if type(v) == "number" then
        if v ~= v or v <= 0 or v >= 1e16 then return nil end
        return string.format("%.0f", v)
    end
    if type(v) == "string" and v:match("^%d+$") and #v >= 10 and #v <= 16 then
        return v
    end
    return nil
end

local function rpcClean(src)
    if type(src) ~= "table" then return nil, "Presence inválida." end
    local out = {}
    local count = 0
    for key, v in pairs(src) do
        if type(key) ~= "string" or not RPC_FIELDS[key] then
            return nil, "Campo desconhecido: " .. tostring(key)
        end
        count += 1
        if count > 24 then return nil, "Campos demais." end
        if v == false or v == "" then
            out[key] = false
        elseif RPC_STRING_MAX[key] then
            if type(v) ~= "string" or #v > RPC_STRING_MAX[key] then
                return nil, "Valor inválido: " .. key
            end
            if (key == "button1link" or key == "button2link") and v:sub(1, 8) ~= "https://" then
                return nil, "Link inválido: " .. key
            end
            out[key] = v
        elseif key == "status" then
            if not RPC_STATUS[v] then return nil, "Status inválido." end
            out[key] = v
        elseif key == "type" then
            local n = tonumber(v)
            if not n or not RPC_TYPES[n] then return nil, "Tipo inválido." end
            out[key] = n
        elseif RPC_STAMPS[key] then
            local s = rpcStamp(v)
            if not s then return nil, "Timestamp inválido: " .. key end
            out[key] = s
        elseif key == "universeId" then
            local n = tonumber(v)
            if not n or n <= 0 or n % 1 ~= 0 then return nil, "universeId inválido." end
            out[key] = string.format("%.0f", n)
        else
            return nil, "Campo desconhecido: " .. key
        end
    end
    return out
end

local function rpcApplyState(state, patch, replace)
    local out = (replace or not state) and {} or table.clone(state)
    for k, v in pairs(patch) do
        if v == false then out[k] = nil else out[k] = v end
    end
    return out
end

local function rpcCall(self, action, presence, limitName)
    local body = { token = self.token, hwid = HWID, id = userId(), instance = RPC_INSTANCE }
    if presence then body.presence = presence end
    return apiRequest("POST", "/rpc/" .. action, body, limitName)
end

local function rpcReset(self)
    self._rpcOn = false
    self._rpcGen = self._rpcGen + 1
    self._rpcState = nil
    self._rpcPatch = nil
    self._rpcFull = false
    self._rpcLive = false
    self._rpcRetry = 0
end

local rpcFlush

local function rpcSchedule(self, delay)
    if self._rpcScheduled then return end
    self._rpcScheduled = true
    task.delay(delay, function()
        self._rpcScheduled = false
        rpcFlush(self)
    end)
end

local function rpcQueue(self, patch, replace)
    self._rpcState = rpcApplyState(self._rpcState, patch, replace)
    self._rpcUsed = true
    if replace then
        self._rpcFull = true
        self._rpcPatch = nil
    elseif not self._rpcFull then
        local p = self._rpcPatch or {}
        for k, v in pairs(patch) do p[k] = v end
        self._rpcPatch = p
    end
    rpcSchedule(self, self.Config.RPC_DEBOUNCE)
end

local function rpcLoop(self, gen)
    while self._rpcOn and self._rpcGen == gen and self.token do
        task.wait(self.Config.RPC_KEEPALIVE)
        if not (self._rpcOn and self._rpcGen == gen and self.token) then break end
        local r = rpcCall(self, "keepalive", nil, "rpc_keep")
        if r and r.replaced then
            rpcReset(self)
            setStatus(self, r.message or "RPC assumido por outra conexão.", "info")
            emit(self, "rpcreplaced", r.message)
            break
        end
        if r and r.relogin then break end
        if r and r.success and r.active == false and self._rpcState then
            self._rpcLive = false
            self._rpcFull = true
            rpcSchedule(self, 0)
        end
    end
end

local function rpcStartLoop(self)
    if self._rpcOn then return end
    self._rpcOn = true
    self._rpcGen = self._rpcGen + 1
    task.spawn(rpcLoop, self, self._rpcGen)
end

rpcFlush = function(self)
    if not self.token or not self.username or not self._rpcState then
        self._rpcPatch = nil
        self._rpcFull = false
        return
    end
    if self._rpcSending then
        rpcSchedule(self, 1)
        return
    end

    local needSet = self._rpcFull or not self._rpcLive
    if not needSet and not self._rpcPatch then return end

    local action = needSet and "set" or "edit"
    local payload = needSet and table.clone(self._rpcState) or self._rpcPatch
    self._rpcPatch = nil
    self._rpcFull = false
    self._rpcSending = true
    local data, err = rpcCall(self, action, payload, "rpc_set")
    self._rpcSending = false

    if data and data.success then
        self._rpcLive = true
        self._rpcRetry = 0
        rpcStartLoop(self)
        if self._rpcPatch or self._rpcFull then
            rpcSchedule(self, self.Config.RPC_DEBOUNCE)
        end
        return
    end

    self._rpcLive = false
    local msg = (data and data.message) or err or "Falha ao atualizar o RPC."

    if data and data.replaced then
        rpcReset(self)
        setStatus(self, msg, "info")
        emit(self, "rpcreplaced", msg)
        return
    end

    if data and data.relogin then
        self._rpcOn = false
        self._rpcGen = self._rpcGen + 1
        self._rpcState = nil
        self._rpcPatch = nil
        self._rpcFull = false
        setStatus(self, msg, "error")
        emit(self, "rpcrelogin", msg)
        return
    end

    self._rpcFull = true
    local code = data and tonumber(data.status) or 0
    local retriable = data == nil or code == 429 or code >= 500
    if retriable and self._rpcRetry < 3 then
        self._rpcRetry += 1
        rpcSchedule(self, 5 * self._rpcRetry)
        return
    end

    self._rpcRetry = 0
    self._rpcFull = false
    setStatus(self, msg, "error")
end

local function rpcReady(self)
    if not self.token or not self.username then
        setStatus(self, "Conecte sua conta primeiro.", "error")
        return false, "no_session"
    end
    return true
end

function RPC:SetPresence(presence)
    local okReady, why = rpcReady(self)
    if not okReady then return false, why end

    local clean, err = rpcClean(presence or {})
    if not clean then
        setStatus(self, err, "error")
        return false, err
    end

    local full = table.clone(RPC_DEFAULT)
    full.timestampsStart = string.format("%.0f", RPC_START)
    if game.GameId and game.GameId > 0 then
        full.universeId = string.format("%.0f", game.GameId)
    end
    for k, v in pairs(clean) do full[k] = v end

    rpcQueue(self, full, true)
    return true
end

function RPC:EditPresence(patch)
    local okReady, why = rpcReady(self)
    if not okReady then return false, why end

    local clean, err = rpcClean(patch or {})
    if not clean then
        setStatus(self, err, "error")
        return false, err
    end
    if next(clean) == nil then return true end

    if not self._rpcState then
        return self:SetPresence(patch)
    end

    rpcQueue(self, clean, false)
    return true
end

function RPC:ClearPresence(silent)
    if not self._rpcUsed then return true end
    local hadToken = self.token ~= nil
    self._rpcOn = false
    self._rpcGen = self._rpcGen + 1
    self._rpcState = nil
    self._rpcPatch = nil
    self._rpcFull = false
    self._rpcLive = false
    self._rpcRetry = 0
    self._rpcUsed = false
    if hadToken then
        task.spawn(function()
            rpcCall(self, "clear", nil, "rpc_keep")
        end)
    end
    if not silent then
        setStatus(self, "RPC removido do Discord.", "info", true)
    end
    return true
end

function RPC:GetRpcState()
    if not self._rpcState then return nil end
    return table.clone(self._rpcState)
end

function RPC:RpcStatus()
    if not self.token then return nil, "no_session" end
    return rpcCall(self, "status", nil, "rpc_keep")
end

local function normKey(key)
    local s = string.upper(tostring(key or ""))
    s = s:gsub("[%s%-]", "_")
    return s
end

function RPC:SetConfig(key, value)
    local name = normKey(key)
    if DEFAULTS[name] == nil then
        return false, "Config desconhecida: " .. tostring(key)
    end
    if type(value) ~= type(DEFAULTS[name]) then
        return false, "Tipo inválido para " .. name
    end
    local r = RANGES[name]
    if r and (value < r[1] or value > r[2]) then
        return false, name .. " deve estar entre " .. r[1] .. " e " .. r[2]
    end
    self.Config[name] = value
    return true
end

function RPC:GetConfig(key)
    return self.Config[normKey(key)]
end

function RPC:On(name, fnc)
    if type(fnc) ~= "function" then
        return false, "Callback inválido."
    end
    self._events[name] = self._events[name] or {}
    table.insert(self._events[name], fnc)
    return true
end

function RPC:GetStatus() return self.status end
function RPC:IsConnected() return self.token ~= nil and self.username ~= nil end
function RPC:GetUsername() return self.username end
function RPC:GetHWID() return HWID end
function RPC:GetPresence() return self.lastPresence end
function RPC:GetVersion() return VERSION end

function RPC:createRPC(options)
    options = options or {}

    if type(options.Config) == "table" then
        for k, v in pairs(options.Config) do
            local ok, err = self:SetConfig(k, v)
            if not ok then warn("[msdoors RPC] " .. tostring(err)) end
        end
    end

    if options.OnStatus then self:On("status", options.OnStatus) end
    if options.OnPresence then self:On("presence", options.OnPresence) end
    if options.OnLogout then self:On("logout", options.OnLogout) end
    if options.OnLyrics then self:On("lyrics", options.OnLyrics) end
    if options.Callback then
        self:On("login", function(info)
            options.Callback(info.username, info.hwid, info)
        end)
    end

    if self.Config.AUTO_CHECK_DC and self.token and not self.username then
        task.spawn(function()
            self:VERIFY(true)
        end)
    end

    return self
end

local api = setmetatable({
    Config = {},
    status = "idle",
    token = loadSession(),
    username = nil,
    lastPresence = nil,
    socket = nil,
    _events = {},
    _loginGen = 0,
    _presenceOn = false,
    _presenceGen = 0,
    _lyricsKey = nil,
    _rpcState = nil,
    _rpcPatch = nil,
    _rpcFull = false,
    _rpcLive = false,
    _rpcOn = false,
    _rpcGen = 0,
    _rpcUsed = false,
    _rpcSending = false,
    _rpcScheduled = false,
    _rpcRetry = 0,
}, RPC)

for k, v in pairs(DEFAULTS) do
    api.Config[k] = v
end

ENV.msdoorsRPC = api

local MSRPC = {}

local function rpcArg(a, b)
    if a == MSRPC then return b end
    return a
end

MSRPC.SetPresence = function(a, b) return api:SetPresence(rpcArg(a, b)) end
MSRPC.EditPresence = function(a, b) return api:EditPresence(rpcArg(a, b)) end
MSRPC.ClearPresence = function() return api:ClearPresence() end
MSRPC.GetPresence = function() return api:GetRpcState() end
MSRPC.GetStatus = function() return api:RpcStatus() end

ENV.MSRPC = MSRPC
shared.MSRPC = MSRPC

return api
