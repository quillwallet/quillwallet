import SwiftUI
import Combine

enum AppLanguage: String, CaseIterable {
    case zh
    case en
}

typealias Formater1<T1> = (T1) -> String
typealias Formater2<T1, T2> = (T1, T2) -> String
typealias Formater3<T1, T2, T3> = (T1, T2, T3) -> String

final class I18n: ObservableObject {
    static let shared = I18n()

    // - 当前设置

    @Published private(set) var currentLang: AppLanguage = .zh
    
    // - App general
    var appName = "Quill Wallet"
    var appNavBack = ""
    var appCancel: String = ""
    var appConfirm: String = ""
    var appSave: String = ""
    var appCopyAddress: String = ""
    var appCopied: String = ""
    
    // - Lock Screen
    var lockCreateWallet = ""
    var lockCreateHint = ""
    var lockOpenHint = ""
    var lockNewPassword = ""
    var lockConfirmPassword = ""
    var lockInputPassword = ""
    var lockCreating = ""
    var lockUnlocking = ""
    var lockCreateConfirm = ""
    var lockUnlockConfirm = ""
    var lockUseTouchId = ""
    var lockWeakPasswordWarn = ""
    var lockPasswordMatchWarn = ""
    var lockTouchIdDisabled = ""
    var lockUSBModeTitle = ""
    var lockUSBModeSubtitle = ""
    var lockUSBAccessWarn = ""
    
    // - Home Screen
    var homeAccountManage = ""
    var homeSetting = ""
    var homeRefreshBalances = ""
    var homeTokenManage = ""
    var homeServerStatus = ""
    var homeTouchIdStatus = ""
    var homeTransfer = ""
    var homeEmptyHint = ""
    var homeImportHint = ""
    var homeImportConfirm = ""
    var homeExitUSB = ""
    
    // token detail
    var tokenDetailSend = ""
    var tokenDetailReceive = ""
    var tokenDetailNetwork = ""
    var tokenDetailType = ""
    var tokenDetailContract = ""
    var tokenDetailDecimals = ""
    var tokenDetailExplorer = ""
    
    // Network Switcher
    var networkSwitcherTitle = ""
    var networkSwitcherSearchHint = ""
    var networkSwitcherManage = ""
    
    // Token Manage
    var tokenManageTitle = ""
    var tokenManageAdd = ""
    var tokenManageSearchHint = ""
    var tokenManageInputEmpty = ""
    var tokenManageNotFound = ""

    // Add Token
    var addTokenTitle = ""
    var addTokenChainSelectHint = ""
    var addTokenTokenHint = ""
    var addTokenInputHint = ""
    var addTokenDetectingFormat: Formater1<String>!
    var addTokenFoundERC721 = ""
    var addTokenFoundERC20 = ""
    var addTokenTokenSymbol = ""
    var addTokenTokenName = ""
    var addTokenTokenDecimals = ""
    var addTokenAddConfirm = ""
    var addTokenAddressWarn = ""
    var addTokenExistFormat = ""
    var addTokenNotFoundFormat: Formater1<String>!
    
    // SendTransfer
    var sendTitle = ""
    var sendFrom = ""
    var sendNext = ""
    var sendToAddressHint = ""
    var sendInputAddressHint = ""
    var sendLockedFormat: Formater1<String>!
    var sendNotFound = ""
    var sendSendConfirm = ""
    var sendAssetSelectHint = ""
    var sendAssetAmountHint = ""
    var sendInputAmountHint = ""
    
    // TransactionConfirm
    var txUnkownChainFormat: Formater1<Int>!
    var txSimulateRevert = ""
    var txSimulateFailure = ""
    var txPageTitle = ""
    var txSourceFormat: Formater2<String, String>!
    var txCardView = ""
    var txShowRawJson = ""
    var txNetwork = ""
    var txRejectConfirm = ""
    var txSummitting = ""
    var txEstimating = ""
    var txSummitConfirm = ""
    var txKeyUnvailableWarn = ""
    var txChainMismatchWarn = ""
    var txChainMismatchFormat: Formater2<String, String>!
    var txSwitchChain = ""
    var txFrom = ""
    var txEstimateGas = ""
    var txTipFormat = ""
    var txCalldataShort = ""
    var txCopyFormat = ""
    var txFoundTokenFormat: Formater1<Int>!
    var txDrawerCollapse = ""
    var txDrawerExpand = ""
    var txTokenInfoFormat: Formater2<String, Int>!
    var txAlreadyAdd = ""
    var txAddWhitelists = ""
    var txEditAllowanceFormat: Formater1<String>!
    var txEditAllowanceHint = ""
    var txEditAllowanceInputHint = ""
    var txCreateContract = ""
    var txSelectorFormat: Formater2<String, Int>!
    
    // Intent View
    var intentSendNative = ""
    var intentReceipt = ""
    var intentParsing = ""
    var intentSendERC20Format: Formater1<String>!
    var intentUnkownERC20 = ""
    var intentRealReceipt = ""
    var intentTokenContractFormat: Formater1<String>!
    // approve
    var intentERC20ApprovalHint = ""
    var intentRevokeFormat: Formater1<String>!
    var intentUnlimitFormat: Formater1<String>!
    var intentAllowanceFormat: Formater2<String, String>!
    var intentEditAllowanceConfirm = ""
    var intentSpender = ""
    var intentApproveERC20Format: Formater1<String>!
    // nft
    var intentNFTApprovalHint = ""
    var intentNFTUnlimit = ""
    var intentNFTRevoke = ""
    var intentNFTContract = ""
    // permit2
    var intentPermit2ApprovalHint = ""
    // smart contract
    var intentSimulationFail = ""
    var intentAssetChangesFormat: Formater1<String>!
    var intentTokenUnverified = ""
    var intentCallContractFormat: Formater1<String>!
    var intentNoTransferFormat: Formater1<String>!
    var intentETHTransferFormat: Formater2<String, String>!
    var intentCallContract = ""
    var intentSimulateLoading = ""
    var intentSimulateNoChanges = ""
    var intentSimualteEstimated = ""
    
    // Gas fee Editor
    var gasEIP1559 = ""
    var gasMaxFeeHint = ""
    var gasMaxFeeInputHint = ""
    var gasTipHint = ""
    var gasTipInputHint = ""
    var gasLimitHint = ""
    var gasLimitMin = ""
    var gasLimitInputHint = ""
    var gasIncludePriority = ""
    var gasFastIncludeFormat: Formater1<Int>!
    var gasNormalIncludeFormat: Formater1<Int>!
    var gasMAxFeeCap = ""
    var gasSaveApply = ""
    var gasMaxFeeWarn = ""
    var gasTipWarn = ""
    var gasLimitWarn = ""
    var gasTipExceedWarn = ""
    var gasTierNormal = ""
    var gasTierFast = ""
    var gasTierCustom = ""
    
    // Network
    var networkTitle = ""
    var networkAddCustom = ""
    var networkSearchHint = ""
    var networkNotFound = ""
    var networkTitleDetail = ""
    var networkTitleAdd = ""
    var networkDelete = ""
    var networkDeleteAlertTitle = ""
    var networkDeleteAlertFormat: Formater1<String>!
    var networkDeleteConfirm = ""
    var networkNameHint = ""
    var networkNameInputHint = ""
    var networkRPCHint = ""
    var networkDetectID = ""
    var networkChainHint = ""
    var networkChainInputHint = ""
    var networkSymbolHint = ""
    var networkSave = ""
    var networkAdd = ""
    var networkNameWarn = ""
    var networkRPCWarn = ""
    var networkChainIdWarn = ""
    var networkSymbolWarn = ""
    var networkChainExistFormat: Formater1<Int>!
    var networkChainMismatchFormat: Formater2<String, String>!
    var networkUnresolvedWarn = ""
    var networkConnectFailFormat: Formater1<String>!
    
    // Address book
    var contactTitle = ""
    var contactAdd = ""
    var contactEmptyHint = ""
    var contactAddFistHint = ""
    var contactSelected = ""
    var contactEdit = ""
    var contactDelete = ""
    var contactNameHint = ""
    var contactNameInputHint = ""
    var contactAddressHint = ""
    
    // Website
    var websiteTitle = ""
    var websiteRevokeAll = ""
    var websiteRevoke = ""
    var websiteRevokeHelp = ""
    var websiteEmpty = ""
    var websiteUsage = ""
    var websiteAlertTitle = ""
    var websiteAlert = ""
    
    // Setting
    var settingTitle = ""
    var settingLockTimerHint = ""
    var settingTimerFormat: Formater1<Int>!
    var settingTimerForever = ""
    var settingTimerWarn = ""
    var settingTimerInfoFormat: Formater1<Int>!
    var settingLanguageHint = ""
    var settingPermit2Hint = ""
    var settingPermit2Info = ""
    var settingPermit2Warn = ""
    var settingSyncHint = ""
    var settingSyncInfo = ""
    var settingChangePassword = ""
    var settingWebsite = ""
    var settingContact = ""
    var settingNetwork = ""
    var settingLock = ""
    var settingQuit = ""
    var settingThemeHint = ""
    var settingThemeSystem = ""
    var settingThemeLight = ""
    var settingThemeDark = ""
    var settingThemeAccent = ""
    
    // Change password
    var changePasswordTitle = ""
    var changePasswordOldHint = ""
    var changePasswordOldInputHint = ""
    var changePasswordNewHint = ""
    var changePasswordNewInputHint = ""
    var changePasswordNewConfirmInputHint = ""
    var changePasswordSuccess = ""
    var changePasswordBusying = ""
    var changePasswordConfirm = ""
    var changePasswordWeakWarn = ""
    var changePasswordMismatchWarn = ""
    var changePasswordNoChangeWarn = ""
    
    // Account
    var accountTitle = ""
    var accountImport = ""
    var accountEmptyHint = ""
    var accountImportFist = ""
    var accountSelected = ""
    var accountItemAction = ""
    // Import
    var importTitle = ""
    var importInfo = ""
    var importNameHint = ""
    var importNameInputHint = ""
    var importKeyHint = ""
    var importKeyInputHint = ""
    var importDeriveFormat = ""
    var importMagicConfirm = ""
    var importConfirm = ""
    // Detail
    var accountDetailTitle = ""
    var accountDeleteAlertTitle = ""
    var accountDeleteAlertFormat: Formater1<String>!
    var accountDeleteComfirm = ""
    var accountNameInputHint = ""
    var accountNameHint = ""
    var accountAddressHint = ""
    var accountExportKey = ""
    var accountExportWarn = ""
    var accountCopied = ""
    var accountCopyAddress = ""
    var accountRevealHint = ""
    var accountRevealConfirm = ""
    var accountRevealWarn = ""
    
    // Sign
    var signRejectConfirm = ""
    var signRequestAccount = ""
    var signAccountUsing = ""
    var signAccountPerm1 = ""
    var signAccountPerm2 = ""
    var signRequestPersonal = ""
    var signPersonalInfo = ""
    var signRequestTypeV4 = ""
    var signType4Proto = ""
    var signType4Struct = ""
    var signType4Contract = ""
    var signType4Message = ""
    var signType4UnkownProto = ""
    var signMethodFormat = ""
    var signRequestUnkown = ""
    var signRequestWarn = ""
    var signDiscloureFormat: Formater1<String>!
    var signCopied = ""
    var signCopyRequest = ""
    var signRequestSign = ""
    var signRequestConnect = ""
    var signSignConfirm = ""
    var signConnectConfirm = ""
    
    
    private init() {
        #if DEBUG
        Self.verifyAllLanguages()
        #endif
        
        // 读取上次保存的语言，首次启动默认中文（或跟随系统）
        let saved = UserDefaults.standard.string(forKey: "app_language")
        let initial = AppLanguage(rawValue: saved ?? "") ?? .en
        switchLang(initial)
    }
    
    #if DEBUG
    private init(forVerificationOnly: Bool) {}
    #endif

    func switchLang(_ lang: AppLanguage) {
        currentLang = lang
        UserDefaults.standard.set(lang.rawValue, forKey: "app_language")

        switch lang {
        case .zh: applyZh()
        case .en: applyEn()
        }
    }

    private func applyEn() {
        appNavBack = "Back"
        appCancel = "Cancel"
        appConfirm = "Confirm"
        appSave = "Save"
        appCopyAddress = "Copy Address"
        appCopied = "Copied"
        
        lockCreateWallet = "Create New Wallet"
        lockCreateHint = "Set a strong password to protect your wallet"
        lockOpenHint = "Enter your password to unlock the wallet"
        lockNewPassword = "New Password (at least 6 characters)"
        lockConfirmPassword = "Confirm Password"
        lockInputPassword = "Enter Password"
        lockCreating = "Generating wallet..."
        lockUnlocking = "Unlocking wallet..."
        lockCreateConfirm = "Create Wallet"
        lockUnlockConfirm = "Unlock Wallet"
        lockUseTouchId = "Unlock with Touch ID"
        lockWeakPasswordWarn = "For asset security, please use at least 6 characters"
        lockPasswordMatchWarn = "Passwords do not match"
        lockTouchIdDisabled = "Touch ID is unavailable or disabled on this device"
        lockUSBModeTitle = "USB Mode"
        lockUSBModeSubtitle = "Store your wallet on USB storage for offline key management."
        lockUSBAccessWarn = "USB access denied. Enable Removable Volumes in System Settings > Privacy & Security > Files and Folders."
        
        homeAccountManage = "Accounts"
        homeSetting = "Security & Settings"
        homeRefreshBalances = "Refresh Balances"
        homeTokenManage = "Manage"
        homeServerStatus = "Local Signing Service Ready (127.0.0.1:8546)"
        homeTouchIdStatus = "Main Account (Touch ID Protected)"
        homeTransfer = "Send"
        homeEmptyHint = "No Wallet Accounts"
        homeImportHint = "Import a private key to manage assets and connect to DApps"
        homeImportConfirm = "Import Account"
        homeExitUSB = "Eject USB Safely"
        
        tokenDetailSend = "Send"
        tokenDetailReceive = "Receive"
        tokenDetailNetwork = "Network"
        tokenDetailType = "Asset Type"
        tokenDetailContract = "Contract"
        tokenDetailDecimals = "Decimals"
        tokenDetailExplorer = "View on Block Explorer"
        
        networkSwitcherTitle = "Select Network"
        networkSwitcherSearchHint = "Search network or Chain ID"
        networkSwitcherManage = "Manage Networks"
        
        tokenManageTitle = "Manage Tokens"
        tokenManageAdd = "Add Custom Token"
        tokenManageSearchHint = "Search token name or contract address"
        tokenManageInputEmpty = "No Tokens"
        tokenManageNotFound = "No matching tokens found"
        
        addTokenTitle = "Add Custom Token"
        addTokenChainSelectHint = "Network"
        addTokenTokenHint = "ERC-20 / NFT Contract Address"
        addTokenInputHint = "Enter or paste 0x contract address"
        addTokenDetectingFormat = { "Detecting token info on \($0)..." }
        addTokenFoundERC721 = "Detected NFT (ERC-721)"
        addTokenFoundERC20 = "Detected Standard ERC-20 Token"
        addTokenTokenSymbol = "Token Symbol"
        addTokenTokenName = "Token Name"
        addTokenTokenDecimals = "Decimals"
        addTokenAddConfirm = "Add Token"
        addTokenAddressWarn = "Please enter a valid 42-character 0x contract address"
        addTokenExistFormat = "This token already exists on %@"
        addTokenNotFoundFormat = { "No token found on \($0), please check the contract address" }
        
        sendTitle = "Send ETH"
        sendFrom = "From"
        sendNext = "Next"
        sendToAddressHint = "Recipient Address (0x...)"
        sendInputAddressHint = "Search by name or 0x prefix..."
        sendLockedFormat = { "Locked: \($0)" }
        sendNotFound = "No matching contact. Please add it in Address Book."
        sendSendConfirm = "Send Asset"
        sendAssetSelectHint = "Select Asset"
        sendAssetAmountHint = "Amount"
        sendInputAmountHint = "e.g. 0.01"
        
        txUnkownChainFormat = { "Unknown Network: \($0)" }
        txSimulateRevert = "Transaction is expected to revert"
        txSimulateFailure = "Transaction simulation or gas estimation failed"
        txPageTitle = "Confirm Transaction"
        txSourceFormat = { "Origin: \($0) · \($1)" }
        txCardView = "Card View"
        txShowRawJson = "Raw Data"
        txNetwork = "Network"
        txRejectConfirm = "Reject"
        txSummitting = "Sending..."
        txEstimating = "Estimating gas fee..."
        txSummitConfirm = "Confirm & Send"
        txKeyUnvailableWarn = "No unlocked private key found, please import one in Accounts"
        txChainMismatchWarn = "Transaction network differs from current network"
        txChainMismatchFormat = { "Requested \($0), current is \($1)" }
        txSwitchChain = "Switch Network"
        txFrom = "From"
        txEstimateGas = "Network Fee"
        txTipFormat = "%@ · Tip: %@"
        txCalldataShort = "Contract Call Data"
        txCopyFormat = "Copy Full Content: %@"
        txFoundTokenFormat = { "New assets found: \($0)" }
        txDrawerCollapse = "Collapse"
        txDrawerExpand = "View Details"
        txTokenInfoFormat = { "\($0) · Decimals \($1)" }
        txAlreadyAdd = "Added"
        txAddWhitelists = "Add to Whitelist"
        txEditAllowanceFormat = { "Edit \($0) Allowance" }
        txEditAllowanceHint = "Enter max token amount this contract can spend (0 to revoke):"
        txEditAllowanceInputHint = "e.g. 100"
        txCreateContract = "Deploy Contract"
        txSelectorFormat = { "Function Selector: \($0) (\($1) bytes)" }
        
        intentSendNative = "Send Native Asset"
        intentReceipt = "Recipient"
        intentParsing = "Parsing transaction details..."
        intentSendERC20Format = { "ERC-20 Transfer (\($0))" }
        intentUnkownERC20 = "Unknown Token Contract Transfer"
        intentRealReceipt = "Actual Recipient"
        intentTokenContractFormat = { "Token Contract (\($0))" }
        intentERC20ApprovalHint = "ERC-20 Token Approval"
        intentRevokeFormat = { "Revoke \($0) Approval" }
        intentUnlimitFormat = { "Unlimited \($0)" }
        intentAllowanceFormat = { "\($0) \($1)" }
        intentEditAllowanceConfirm = "Edit Allowance"
        intentSpender = "Spender"
        intentApproveERC20Format = { "Approve Token (\($0))" }
        intentNFTApprovalHint = "NFT Collection Approval"
        intentNFTUnlimit = "Approve All NFTs in Collection"
        intentNFTRevoke = "Collection Approval Revoked"
        intentNFTContract = "NFT Contract"
        intentPermit2ApprovalHint = "Permit2 Approval"
        intentSimulationFail = "Simulation Failed: Transaction will likely revert"
        intentAssetChangesFormat = { "Estimated Asset Changes (\($0))" }
        intentTokenUnverified = "Unverified"
        intentCallContractFormat = { "Contract Interaction (\($0))" }
        intentNoTransferFormat = { "No \($0) Outflow" }
        intentETHTransferFormat = { "- \($0) \($1)" }
        intentCallContract = "Contract"
        intentSimulateLoading = "Simulating on-chain asset changes..."
        intentSimulateNoChanges = "Simulation: No immediate balance changes"
        intentSimualteEstimated = "Pre-check passed (Current RPC does not support asset simulation)"
        
        gasEIP1559 = "Network Fee (EIP-1559)"
        gasMaxFeeHint = "Max Fee"
        gasMaxFeeInputHint = "e.g. 15.0"
        gasTipHint = "Priority Fee (Tip)"
        gasTipInputHint = "e.g. 0.15"
        gasLimitHint = "Gas Limit"
        gasLimitMin = "Min 21000"
        gasLimitInputHint = "e.g. 21000"
        gasIncludePriority = "Inclusion Priority"
        gasFastIncludeFormat = { "Fast (\($0)th percentile)" }
        gasNormalIncludeFormat = { "Standard (\($0)th percentile)" }
        gasMAxFeeCap = "Max Network Fee Cap"
        gasSaveApply = "Save & Apply"
        gasMaxFeeWarn = "Please enter a valid max fee"
        gasTipWarn = "Please enter a valid priority fee"
        gasTipExceedWarn = "Max fee cannot be lower than priority fee"
        gasLimitWarn = "Gas limit cannot be less than 21000"
        gasTierNormal = "Standard"
        gasTierFast = "Fast"
        gasTierCustom = "Custom"
        
        networkTitle = "Networks"
        networkAddCustom = "Add Custom Network"
        networkSearchHint = "Search network name, Chain ID, or symbol"
        networkNotFound = "No matching networks found"
        networkTitleDetail = "Network Details"
        networkTitleAdd = "Add Network"
        networkDelete = "Remove Network"
        networkDeleteAlertTitle = "Remove this network?"
        networkDeleteAlertFormat = { "Are you sure you want to remove \"\($0)\" from your local network list?" }
        networkDeleteConfirm = "Remove"
        networkNameHint = "Network Name"
        networkNameInputHint = "e.g. Base"
        networkRPCHint = "RPC URL"
        networkDetectID = "Detect ID"
        networkChainHint = "Chain ID"
        networkChainInputHint = "e.g. 8453"
        networkSymbolHint = "Currency Symbol"
        networkSave = "Save Changes"
        networkAdd = "Add Network"
        networkNameWarn = "Please enter a network name"
        networkRPCWarn = "Please enter a valid http/https RPC URL"
        networkChainIdWarn = "Chain ID must be a positive integer"
        networkSymbolWarn = "Please enter a native currency symbol"
        networkChainExistFormat = { "Chain ID \($0) already exists, please edit the existing network" }
        networkChainMismatchFormat = { "Warning: RPC returned Chain ID (\($0)) differs from entered (\($1))" }
        networkUnresolvedWarn = "Unable to resolve Chain ID from this RPC"
        networkConnectFailFormat = { "Connection failed: \($0)" }
        
        contactTitle = "Address Book"
        contactAdd = "Add New Contact"
        contactEmptyHint = "No Saved Contacts"
        contactAddFistHint = "Add First Contact"
        contactSelected = "Selected"
        contactEdit = "Edit Contact"
        contactDelete = "Delete Contact"
        contactNameHint = "Label"
        contactNameInputHint = "e.g. Exchange Deposit, Test Wallet"
        contactAddressHint = "Ethereum Address"
        
        websiteTitle = "Connected Sites"
        websiteRevokeAll = "Disconnect All"
        websiteRevoke = "Disconnect"
        websiteRevokeHelp = "Revoke connection permission for this site"
        websiteEmpty = "No Connected DApps"
        websiteUsage = "Sites you approve to connect in your browser will appear here"
        websiteAlertTitle = "Disconnect all sites?"
        websiteAlert = "All DApps will need to request permission again on your next visit."
        
        settingTitle = "Security & Settings"
        settingLockTimerHint = "Auto-Lock Timer"
        settingTimerFormat = { "\($0) min" }
        settingTimerForever = "Never"
        settingTimerWarn = "Warning: Private keys in memory will only be cleared when locked manually"
        settingTimerInfoFormat = { "Clear keys and lock after \($0) min of inactivity" }
        settingLanguageHint = "Language"
        settingPermit2Hint = "Block Permit2 Offline Approvals"
        settingPermit2Info = "Enabled: Blocks ERC-20 Permit2 offline signatures, forcing DApps to use on-chain Approve transactions."
        settingPermit2Warn = "Warning: Disabled. DApps can request gasless offline token approvals. Verify parameters carefully."
        settingSyncHint = "Global Tab Sync on Account Switch"
        settingSyncInfo = "Syncs only the active tab by default; background tabs stay unchanged for privacy"
        settingChangePassword = "Change Password"
        settingWebsite = "Connected Sites"
        settingContact = "Address Book"
        settingNetwork = "Networks"
        settingLock = "Lock Wallet Now"
        settingQuit = "Quit Wallet"
        settingThemeHint = "Appearance"
        settingThemeSystem = "System"
        settingThemeLight = "Light"
        settingThemeAccent = "Accent"
        settingThemeDark = "Dark"
        
        changePasswordTitle = "Change Password"
        changePasswordOldHint = "Current Password"
        changePasswordOldInputHint = "Enter current password"
        changePasswordNewHint = "New Password"
        changePasswordNewInputHint = "Enter new password (at least 6 characters)"
        changePasswordNewConfirmInputHint = "Confirm new password"
        changePasswordSuccess = "Password changed successfully! Returning..."
        changePasswordBusying = "Re-encrypting vault..."
        changePasswordConfirm = "Change Password"
        changePasswordWeakWarn = "New password must be at least 6 characters"
        changePasswordMismatchWarn = "New passwords do not match"
        changePasswordNoChangeWarn = "New password cannot be the same as the current password"
        
        accountTitle = "Accounts"
        accountImport = "Import Private Key"
        accountEmptyHint = "No Imported Accounts"
        accountImportFist = "Import First Ethereum Account"
        accountSelected = "Active"
        accountItemAction = "Account Details (Rename / Export Key / Remove)"
        // import
        importTitle = "Import Private Key"
        importInfo = "Private keys are encrypted locally and never uploaded."
        importNameHint = "Account Name"
        importNameInputHint = "e.g. Main Account, DeFi Wallet"
        importKeyHint = "Ethereum Private Key (64-char Hex)"
        importKeyInputHint = "Paste private key (with or without 0x prefix)"
        importDeriveFormat = "Derived Address: %@...%@"
        importMagicConfirm = "Generate Burner Wallet"
        importConfirm = "Confirm Import"
        
        // Detail
        accountDetailTitle = "Account Details"
        accountDeleteAlertTitle = "Remove this account?"
        accountDeleteAlertFormat = { "Ensure you have backed up the private key for \"\($0)\". It cannot be recovered once removed." }
        accountDeleteComfirm = "Remove"
        accountNameInputHint = "Enter new name"
        accountNameHint = "Account Name"
        accountAddressHint = "Wallet Address"
        accountExportKey = "Export Private Key"
        accountExportWarn = "Never share or take screenshots of your private key"
        accountCopied = "Copied to clipboard"
        accountCopyAddress = "Copy Private Key"
        accountRevealHint = "Enter password to view private key"
        accountRevealConfirm = "Verify & Reveal"
        accountRevealWarn = "Incorrect password"
        
        // Sign
        signRejectConfirm = "Reject"
        signRequestAccount = "Connection & Account Request"
        signAccountUsing = "Active"
        signAccountPerm1 = "Allow this site to view your public wallet address and balance"
        signAccountPerm2 = "Allow this site to send transaction or signature requests"
        signRequestPersonal = "Sign Message Request"
        signPersonalInfo = "Usually used for login authentication and costs no gas."
        signRequestTypeV4 = "Sign Typed Data Request"
        signType4Proto = "Protocol"
        signType4Struct = "Data Structure"
        signType4Contract = "Verifying Contract"
        signType4Message = "Message"
        signType4UnkownProto = "Unknown Protocol"
        signRequestUnkown = "Unknown RPC Request"
        signMethodFormat = "Method: %@"
        signRequestWarn = "Expand the raw request data below and verify all parameters carefully before proceeding."
        signDiscloureFormat = { "View Raw Request Data (\($0))" }
        signCopied = "Copied"
        signCopyRequest = "Copy Payload"
        signRequestSign = "Signature Request"
        signRequestConnect = "Connection Request"
        signSignConfirm = "Sign"
        signConnectConfirm = "Connect"
    }
    
    private func applyZh() {
        appNavBack = "返回"
        appCancel = "取消"
        appConfirm = "确定"
        appSave = "保存"
        appCopyAddress = "复制地址"
        appCopied = "已复制地址"
        
        lockCreateWallet = "创建新钱包"
        lockCreateHint = "设置高强度锁屏密码以保护钱包"
        lockOpenHint = "输入锁屏密码以解锁钱包"
        lockNewPassword = "设置新密码 (至少 6 位)"
        lockConfirmPassword = "再次确认密码"
        lockInputPassword = "输入锁屏密码"
        lockCreating = "正在生成钱包..."
        lockUnlocking = "正在解锁钱包..."
        lockCreateConfirm = "生成加密钱包"
        lockUnlockConfirm = "解锁钱包"
        lockUseTouchId = "使用 Touch ID 解锁"
        lockWeakPasswordWarn = "为了资产安全，锁屏密码请至少设置 6 位"
        lockPasswordMatchWarn = "两次输入的密码不一致"
        lockTouchIdDisabled = "当前设备不支持或未开启 Touch ID"
        lockUSBModeTitle = "USB 模式"
        lockUSBModeSubtitle = "在 USB 存储中创建钱包，方便私钥的离线管理."
        lockUSBAccessWarn = "无法访问 USB 存储，请在「系统设置 → 隐私与安全性 → 文件和文件夹」中允许访问可移动宗卷."
        
        homeAccountManage = "管理账户"
        homeSetting = "安全与设置"
        homeRefreshBalances = "刷新余额"
        homeTokenManage = "管理"
        homeServerStatus = "本地签名服务已就绪 (127.0.0.1:8546)"
        homeTouchIdStatus = "主账户 (Touch ID 保护)"
        homeTransfer = "转账"
        homeEmptyHint = "暂无钱包账户"
        homeImportHint = "导入私钥以管理资产与连接 DApp"
        homeImportConfirm = "导入账户"
        homeExitUSB = "安全推出USB设备"
        
        tokenDetailSend = "发送"
        tokenDetailReceive = "收款"
        tokenDetailNetwork = "所属网络"
        tokenDetailType = "资产类型"
        tokenDetailContract = "合约地址"
        tokenDetailDecimals = "精度 (Decimals)"
        tokenDetailExplorer = "在区块浏览器中查看"
        
        networkSwitcherTitle = "切换网络"
        networkSwitcherSearchHint = "搜索网络或 Chain ID"
        networkSwitcherManage = "管理网络配置"
        
        tokenManageTitle = "管理代币"
        tokenManageAdd = "添加自定义代币"
        tokenManageSearchHint = "搜索代币名称或合约地址"
        tokenManageInputEmpty = "暂无代币"
        tokenManageNotFound = "未找到匹配的代币"
        
        addTokenTitle = "添加自定义代币"
        addTokenChainSelectHint = "所属网络"
        addTokenTokenHint = "ERC-20 / NFT 合约地址"
        addTokenInputHint = "输入或粘贴 0x 开头的合约地址"
        addTokenDetectingFormat = { "正在「\($0)」识别代币信息..." }
        addTokenFoundERC721 = "已识别 NFT (ERC-721)"
        addTokenFoundERC20 = "已识别标准 ERC-20 代币"
        addTokenTokenSymbol = "代币符号"
        addTokenTokenName = "代币全称"
        addTokenTokenDecimals = "精度 (Decimals)"
        addTokenAddConfirm = "确认添加"
        addTokenAddressWarn = "请输入有效的 42 位 0x 合约地址"
        addTokenExistFormat = "「%@」下该 Token 已经存在了"
        addTokenNotFoundFormat = { "未在「\($0)」查询到代币信息，请检查合约地址" }
        sendTitle = "发送 ETH"
        sendFrom = "发送账户"
        sendNext = "下一步"
        sendToAddressHint = "接收地址(0x...)"
        sendInputAddressHint = "输入备注名或 0x 前缀搜索..."
        sendLockedFormat = { "已锁定: \($0)" }
        sendNotFound = "地址簿中无匹配项，请先在地址簿中添加."
        sendSendConfirm = "发送资产"
        sendAssetSelectHint = "请选择要发送的资产"
        sendAssetAmountHint = "发送数量"
        sendInputAmountHint = "例如: 0.01"
        
        txUnkownChainFormat = { "未知网路: \($0)" }
        txSimulateRevert = "交易预计将会回滚"
        txSimulateFailure = "交易仿真或估气失败"
        txPageTitle = "确认链上交易"
        txSourceFormat = { "来源: \($0) · \($1)" }
        txCardView = "卡片视图"
        txShowRawJson = "原始数据"
        txNetwork = "发送网络"
        txRejectConfirm = "拒绝交易"
        txSummitting = "发送中..."
        txEstimating = "估算网络费中..."
        txSummitConfirm = "确认并发送"
        txKeyUnvailableWarn = "未检测到已解锁的私钥，请先在账户管理中导入"
        txChainMismatchWarn = "交易网络与当前网络不一致"
        txChainMismatchFormat = { "请求网络为 \($0)，当前为 \($1)" }
        txSwitchChain = "切换网络"
        txFrom = "发送方 (From)"
        txEstimateGas = "预估网络费"
        txTipFormat = "%@·优先费: %@"
        txCalldataShort = "合约调用数据 (Data 摘要)"
        txCopyFormat = "复制完整内容: %@"
        txFoundTokenFormat = { "发现 \($0) 个新资产" }
        txDrawerCollapse = "收起"
        txDrawerExpand = "查看详情"
        txTokenInfoFormat = { "\($0) · 精度 \($1)" }
        txAlreadyAdd = "已加入"
        txAddWhitelists = "加入白名单"
        txEditAllowanceFormat = { "修改 \($0) 授权额度" }
        txEditAllowanceHint = "输入允许该合约动用的最大代币数量（输入 0 为撤销授权）："
        txEditAllowanceInputHint = "例如：100"
        txCreateContract = "创建合约"
        txSelectorFormat = { "函数选择器: \($0) (共 \($1) 字节)" }
        
        intentSendNative = "发送原生资产"
        intentReceipt = "接收方"
        intentParsing = "正在解析交易详情..."
        intentSendERC20Format = { "ERC-20 代币转账 (\($0))" }
        intentUnkownERC20 =  "⚠️ 未知代币合约转账"
        intentRealReceipt = "真实收款人"
        intentTokenContractFormat = { "代币合约 (\($0))" }
        intentERC20ApprovalHint = "ERC-20 额度授权"
        intentRevokeFormat = { "撤销 \($0) 授权" }
        intentUnlimitFormat = { "无限量 \($0)" }
        intentAllowanceFormat = { "\($0) \($1)" }
        intentEditAllowanceConfirm = "修改授权额度"
        intentSpender = "被授权方 (Spender)"
        intentApproveERC20Format = { "授权代币 (\($0))" }
        intentNFTApprovalHint = "NFT 系列授权"
        intentNFTUnlimit = "授权操作全部 NFT"
        intentNFTRevoke = "已关闭全系列权限"
        intentNFTContract = "NFT 合约地址"
        intentPermit2ApprovalHint = "Permit2 额度授权"
        intentSimulationFail = "仿真失败：交易预计将会回滚"
        intentAssetChangesFormat = { "预计资产变化 (\($0))" }
        intentTokenUnverified = "未验证"
        intentCallContractFormat = { "智能合约交互 (\($0))" }
        intentNoTransferFormat = { "无 \($0) 转出" }
        intentETHTransferFormat = { "- \($0) \($1)" }
        intentCallContract = "交互合约"
        intentSimulateLoading = "正在仿真预演链上资产变化..."
        intentSimulateNoChanges = "仿真预演：无即时资产余额变动"
        intentSimualteEstimated = "已通过交易预检（当前节点不支持资产变动仿真）"
        
        gasEIP1559 = "网络费用 (EIP-1559)"
        gasMaxFeeHint = "最大费用 (Max Fee)"
        gasMaxFeeInputHint = "例如: 15.0"
        gasTipHint = "优先级费用 (Tip)"
        gasTipInputHint = "例如: 0.15"
        gasLimitHint = "总 Gas 上限 (Gas Limit)"
        gasLimitMin = "最低 21000"
        gasLimitInputHint = "例如: 21000"
        gasIncludePriority = "打包优先级"
        gasFastIncludeFormat = { "优先打包 (\($0)% 分位)" }
        gasNormalIncludeFormat = { "常规打包 (\($0)% 分位)" }
        gasMAxFeeCap = "最高网络费封顶"
        gasSaveApply = "保存应用"
        gasMaxFeeWarn = "请输入有效的最大费用"
        gasTipWarn = "请输入有效的优先级费用"
        gasTipExceedWarn = "最大费用不能低于优先级费用"
        gasLimitWarn = "Gas 上限不能低于 21000"
        gasTierNormal = "标准"
        gasTierFast = "快速"
        gasTierCustom = "自定义"
        
        networkTitle = "网络管理"
        networkAddCustom = "添加自定义网络"
        networkSearchHint = "搜索网络名称、Chain ID 或符号"
        networkNotFound = "未找到匹配的网络"
        networkTitleDetail = "网络详情"
        networkTitleAdd = "添加网络"
        networkDelete = "移除网络"
        networkDeleteAlertTitle = "移除此网络？"
        networkDeleteAlertFormat = { "确定要从本地网络列表中移除「\($0)」吗？" }
        networkDeleteConfirm = "确认移除"
        networkNameHint = "网络名称"
        networkNameInputHint = "例如：Base"
        networkRPCHint = "RPC 节点"
        networkDetectID = "探测 ID"
        networkChainHint = "Chain ID"
        networkChainInputHint = "例如：8453"
        networkSymbolHint = "代币符号"
        networkSave = "保存修改"
        networkAdd = "添加网络"
        networkNameWarn = "请输入网络名称"
        networkRPCWarn = "请输入有效的 http/https RPC 地址"
        networkChainIdWarn = "Chain ID 必须是正整数"
        networkSymbolWarn = "请输入原生代币符号"
        networkChainExistFormat = { "Chain ID \($0) 已存在，请直接编辑现有网络" }
        networkChainMismatchFormat = { "警告：节点返回的 Chain ID (\($0)) 与当前网络 (\($1)) 不一致" }
        networkUnresolvedWarn = "无法从该节点解析 Chain ID"
        networkConnectFailFormat = { "节点连接失败：\($0)" }
        
        contactTitle = "常用地址簿"
        contactAdd = "添加新联系人"
        contactEmptyHint = "暂无常用地址"
        contactAddFistHint = "添加第一个联系人"
        contactSelected = "当前选中"
        contactEdit = "编辑联系人"
        contactDelete = "删除该联系人"
        contactNameHint = "备注名称"
        contactNameInputHint = "如: 交易所充值、测试小号"
        contactAddressHint = "以太坊地址"
        
        websiteTitle = "已连接网站"
        websiteRevokeAll = "全部断开"
        websiteRevoke = "断开"
        websiteRevokeHelp = "撤销该网站的连接授权"
        websiteEmpty = "暂无已授权的 DApp 网站"
        websiteUsage = "当你在浏览器中同意网站连接请求后，授权记录会保存在这里"
        websiteAlertTitle = "断开所有网站连接？"
        websiteAlert = "断开后，所有 DApp 网页下次访问时都需要重新请求你的连接授权。"
        
        settingTitle = "安全与设置"
        settingLockTimerHint = "自动锁定时间"
        settingTimerFormat = { "\($0) 分钟" }
        settingTimerForever = "永不"
        settingTimerWarn = "警告：仅在手动点击锁定时才会清除内存私钥"
        settingTimerInfoFormat = { "无操作 \($0) 分钟后自动清除内存私钥并上锁" }
        settingLanguageHint = "界面语言"
        settingPermit2Hint = "拦截 Permit2 离线授权"
        settingPermit2Info = "已开启：自动屏蔽 ERC-20 Permit2 离线签名，强制 DApp 降级为安全的链上 Approve 交易。"
        settingPermit2Warn = "警告：已关闭拦截，允许 DApp 请求免 Gas 离线代币授权，请务必仔细核对签名参数。"
        settingSyncHint = "账户切换时标签页全局同步"
        settingSyncInfo = "默认仅同步当前标签页，后台网页保持原状以保护隐私"
        settingChangePassword = "修改锁屏密码"
        settingWebsite = "已连接网站"
        settingContact = "常用地址簿"
        settingNetwork = "网络管理"
        settingLock = "立即锁定钱包"
        settingQuit = "退出钱包"
        settingThemeHint = "外观主题"
        settingThemeSystem = "跟随系统"
        settingThemeLight = "浅色"
        settingThemeAccent = "蔚蓝"
        settingThemeDark = "深色"
        
        changePasswordTitle = "修改锁屏密码"
        changePasswordOldHint = "验证当前密码"
        changePasswordOldInputHint = "输入当前旧密码"
        changePasswordNewHint = "设置新锁屏密码"
        changePasswordNewInputHint = "输入新密码 (至少 6 位)"
        changePasswordNewConfirmInputHint = "再次确认新密码"
        changePasswordSuccess = "锁屏密码修改成功！正在返回..."
        changePasswordBusying = "正在重新封装信封..."
        changePasswordConfirm = "确认修改密码"
        changePasswordWeakWarn = "新密码长度请至少设置 6 位"
        changePasswordMismatchWarn = "两次输入的新密码不一致"
        changePasswordNoChangeWarn = "新密码不能与当前旧密码相同"
        
        accountTitle = "多账户管理"
        accountImport = "导入新私钥"
        accountEmptyHint = "暂无已导入的账户"
        accountImportFist = "导入首个以太坊账户"
        accountSelected = "使用中"
        accountItemAction = "账户详情（重命名 / 导出私钥 / 移除）"
        // import
        importTitle = "导入私钥账户"
        importInfo = "私钥仅在本地加密保存，绝不上传网络。"
        importNameHint = "账户名称"
        importNameInputHint = "例如：主交易账户、DeFi 专号"
        importKeyHint = "以太坊私钥 (64 位 Hex)"
        importKeyInputHint = "粘贴私钥（支持带或不带 0x 前缀）"
        importDeriveFormat = "推导地址：%@...%@"
        importMagicConfirm = "生成临时钱包"
        importConfirm = "确认导入"
        // Detail
        accountDetailTitle = "账户详情"
        accountDeleteAlertTitle = "移除此账户？"
        accountDeleteAlertFormat = { "请确保已备份「\($0)」的私钥，移除后无法从本地恢复。" }
        accountDeleteComfirm = "确认移除"
        accountNameInputHint = "输入新名称"
        accountNameHint = "账户名称"
        accountAddressHint = "钱包地址"
        accountExportKey = "导出私钥"
        accountExportWarn = "切勿向任何人泄露或截图保存此私钥"
        accountCopied = "已复制到剪贴板"
        accountCopyAddress = "复制私钥"
        accountRevealHint = "输入锁屏密码以查看私钥"
        accountRevealConfirm = "验证并显示"
        accountRevealWarn = "锁屏密码错误"
        
        // Sign
        signRejectConfirm = "拒绝"
        signRequestAccount = "请求连接并读取账户"
        signAccountUsing = "使用中"
        signAccountPerm1 = "允许该网站查看你的公开钱包地址与余额"
        signAccountPerm2 = "允许向你发起交易或签名弹窗"
        signRequestPersonal = "请求签署文本消息"
        signPersonalInfo = "此签名通常用于登录身份验证，不会消耗任何 Gas 费用。"
        signRequestTypeV4 = "请求签署结构化数据"
        signType4Proto = "签名协议"
        signType4Struct = "数据结构"
        signType4Contract = "校验合约"
        signType4Message = "签名内容 (Message)"
        signType4UnkownProto =  "未知协议"
        signRequestUnkown = "未知 RPC 请求"
        signMethodFormat = "方法名: %@"
        signRequestWarn = "请展开下方原始请求数据仔细核对参数后再决定是否放行。"
        signDiscloureFormat = { "查看原始请求数据 (\($0))" }
        signCopied = "已复制"
        signCopyRequest = "复制报文"
        signRequestSign = "请求进行数字签名验证"
        signRequestConnect = "请求建立本地安全连接"
        signSignConfirm = "确认签名"
        signConnectConfirm = "允许连接"
        
    }
}

#if DEBUG
extension I18n {
    /// 遍历所有语言，各自使用独立的全新空白实例进行隔离校验
    static func verifyAllLanguages() {
        for lang in AppLanguage.allCases {
            let cleanInstance = I18n(forVerificationOnly: true)
            switch lang {
            case .zh: cleanInstance.applyZh()
            case .en: cleanInstance.applyEn()
            }
            cleanInstance.verifyCompleteness(for: lang)
        }
    }

    private func verifyCompleteness(for lang: AppLanguage) {
        let mirror = Mirror(reflecting: self)
        var missingKeys: [String] = []
        let ignoredKeys: Set<String> = ["_currentLang", "currentLang"]

        for child in mirror.children {
            guard let key = child.label, !ignoredKeys.contains(key) else { continue }

            // 1. 检查普通 String 是否为空
            if let strValue = child.value as? String {
                if strValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    missingKeys.append("\(key) (Empty String)")
                }
            }
            // 2. 检查隐式解包闭包 (Formater1/2/3) 是否仍为 nil
            else {
                let valueMirror = Mirror(reflecting: child.value)
                if valueMirror.displayStyle == .optional && valueMirror.children.isEmpty {
                    missingKeys.append("\(key) (Nil Formater)")
                }
            }
        }

        if !missingKeys.isEmpty {
            let report = missingKeys.joined(separator: "\n  - ")
            print("⚠️ [I18n 自检警告] 语言 [\(lang.rawValue)] 存在 \(missingKeys.count) 个未初始化的文案：\n  - \(report)")
            // 如需漏填时直接触发断言中断，可取消下一行注释：
            // assertionFailure("I18n [\(lang.rawValue)] 存在漏填项")
        } else {
            let totalCount = mirror.children.count - 1
            print("✅ [I18n 自检通过] 语言 [\(lang.rawValue)] 全部 \(totalCount) 项文案均已完整配置。")
        }
    }
}
#endif
