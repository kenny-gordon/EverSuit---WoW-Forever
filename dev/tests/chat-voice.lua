local EC, chat, channel = EverCore, EverChat, ChatFrameChannelButton
local function check(value, message) __checks = __checks + 1; assert(value, message) end
local view = channel.EverChatSkin
check(chat.ready and view and view.voiceActive, "active voice is detected before the chat skin is created")
check(channel.Icon:GetTexture() == "native-headset" and channel.Icon:GetAlpha() == 1
    and not view.icon:IsShown(), "an already-active voice channel keeps its native headset")
channel:GetScript("OnMouseDown")(channel)
check(channel.Icon:GetAlpha() == 0.8, "native active-voice pressed feedback is preserved")
channel:GetScript("OnMouseUp")(channel)
check(channel.Icon:GetAlpha() == 1, "native active-voice mouse-up feedback is preserved")
channel:SetIconToState(false)
check(channel.Icon:GetAlpha() == 0 and view.icon:IsShown(), "leaving voice restores the flat channel symbol")
EC.Options:SetOption("EverChat", "enabled", false)
channel:SetIconToState(true)
EC.Options:SetOption("EverChat", "enabled", true)
check(channel.Icon:GetAlpha() == 1 and not view.icon:IsShown(),
    "voice changes while styling is disabled remain visible when it is re-enabled")
check(#__errors == 0, table.concat(__errors, "\n"))
