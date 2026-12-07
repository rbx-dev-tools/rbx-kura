-- The Roblox globals `src/core/services/findRobloxEngine.luau` reads, for the analysis of this
-- repository on the standard platform, which knows none of them. Only those five, with the
-- narrowest types that file needs: any other use of them in this repository is an error of the
-- analysis. A game that analyses with the Roblox definitions never loads this file.
declare game: unknown
declare task: unknown
declare Instance: unknown
declare Enum: unknown
declare function warn(message: string): ()

-- The enums the documentation examples answer Roblox with, shaped as in the Roblox definitions: a
-- type of its own per enum, so that an item looked up by a computed name does not analyse, as in a
-- game. The examples take `Enum` as a parameter of type `RobloxEnums`.
declare extern type EnumProductPurchaseDecision with end
declare extern type EnumProductPurchaseDecisionList with
    PurchaseGranted: EnumProductPurchaseDecision
    NotProcessedYet: EnumProductPurchaseDecision
end
declare extern type EnumReceiptDecision with end
declare extern type EnumReceiptDecisionList with
    Processed: EnumReceiptDecision
    NotProcessedYet: EnumReceiptDecision
end
declare extern type EnumReceiptType with end
declare extern type EnumReceiptTypeList with
    DeveloperProduct: EnumReceiptType
end
declare extern type EnumAnalyticsEconomyFlowType with end
declare extern type EnumAnalyticsEconomyFlowTypeList with
    Source: EnumAnalyticsEconomyFlowType
    Sink: EnumAnalyticsEconomyFlowType
end
declare extern type RobloxEnums with
    AnalyticsEconomyFlowType: EnumAnalyticsEconomyFlowTypeList
    ProductPurchaseDecision: EnumProductPurchaseDecisionList
    ReceiptDecision: EnumReceiptDecisionList
    ReceiptType: EnumReceiptTypeList
end
