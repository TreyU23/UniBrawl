--!strict
-- Network contract shared by client and server.
--
-- Client -> server: ONE RemoteFunction ("Request") carrying an action name + payload, plus
-- one RemoteEvent ("UseAbility") for the time-critical combat path.
-- Server -> client: ONE RemoteEvent ("Push") carrying a kind + payload.
-- The server never invokes a client RemoteFunction (a malicious client could hang it).

local Net = {}

Net.FolderName = "UniBrawlNet"
Net.RequestName = "Request"
Net.AbilityName = "UseAbility"
Net.PushName = "Push"

Net.Action = {
	GetState = "GetState",
	ChooseStarter = "ChooseStarter",
	BuyPack = "BuyPack", -- coins; adds an unopened pack
	OpenPack = "OpenPack", -- consumes an unopened pack and returns the 5 face-down cards
	ChoosePackCard = "ChoosePackCard",
	QuickOpen = "QuickOpen", -- buy (coins) + open in one step
	BuyTranscendentSelect = "BuyTranscendentSelect", -- coins; grants the one-time credit
	ChooseTranscendent = "ChooseTranscendent", -- spend the credit on a specific transcendent
	SellChars = "SellChars",
	SellDuplicates = "SellDuplicates",
	ToggleLock = "ToggleLock",
	Equip = "Equip",
	BuyAfkUpgrade = "BuyAfkUpgrade",
	BuySlots = "BuySlots",
	BuyPotion = "BuyPotion",
	UsePotion = "UsePotion",
	ClaimQuest = "ClaimQuest",
	ClaimEventPrize = "ClaimEventPrize",
	StartAwakening = "StartAwakening",
	BuyEventCharacter = "BuyEventCharacter",
	EnterWorld = "EnterWorld",
	ReturnToLobby = "ReturnToLobby",
	SetSettings = "SetSettings",
	SetAutoRip = "SetAutoRip",
	TradeRequest = "TradeRequest",
	TradeRespond = "TradeRespond",
	TradeOffer = "TradeOffer",
	TradeReady = "TradeReady",
	TradeCancel = "TradeCancel",
	PlaceBounty = "PlaceBounty",
	BuyProduct = "BuyProduct", -- Robux (prompts a DevProduct purchase)
} :: { [string]: string }

Net.Push = {
	State = "State", -- partial profile snapshot
	Notify = "Notify", -- { text, kind }
	Trade = "Trade", -- trade session snapshot / request / closed
	Reveal = "Reveal", -- auto-rip result
	Dash = "Dash", -- apply a dash impulse on the owning client
	Bounties = "Bounties", -- current bounty list
	Fx = "Fx", -- lightweight client-side effects (screen shake, text)
} :: { [string]: string }

-- Standard reply shape for Request.
export type Reply = {
	ok: boolean,
	err: string?,
	[string]: any,
}

return Net
