// TODO: add support to multiple sounds to one keyword, separated by comma, semicolon or something (maybe configurable via cvar)
// TODO: improve sections in .ini file, something like general, sounds, etc.
// TODO: ADd cvar for exact_match for keys
// TODO: Add cvar to determine who can play and who can hear sounds
// TODO: Add cvar to allow/disallow usage of the plugin for bots

#include <amxmodx>
#include <fakemeta>

#define PLUGIN_NAME  			"PeruHL Precacher (+chat sounds)"
#define PLUGIN_VERSION 			"1.0.1"
#define PLUGIN_AUTHOR  			"7mochi"

#define MESSAGE_LENGTH          1024

new bool:g_bChatSoundsEnabled = false;
new bool:g_bChatSoundsAllowBots = false;
new Float:g_fChatSoundsMinDelay = 0.0;
new Float:g_fNextAllowedSoundTime = 0.0;
new bool:g_bPlayerSoundsEnabled[MAX_PLAYERS + 1];

enum aIniSections {
    SECTION_NONE = 0,
    SECTION_SOUNDS,
    SECTION_MODELS
};

new aIniSections:g_hCurrentSection = SECTION_NONE;
new Trie:g_iTrieExpectedSounds;
new Array:g_aExpectedModels;

new g_iPluginFlags;

#pragma semicolon 1

public plugin_init() {
    register_plugin(PLUGIN_NAME, PLUGIN_VERSION, PLUGIN_AUTHOR);

    bind_pcvar_num(create_cvar("chat_sounds_enabled", "1", FCVAR_NONE, "Enable or disable chat sounds (0 = disabled, 1 = enabled)", true, 0.0, true, 1.0), g_bChatSoundsEnabled);
    bind_pcvar_num(create_cvar("chat_sounds_allow_bots", "0", FCVAR_NONE, "Allow bots to use and hear chat sounds (0 = disabled, 1 = enabled)", true, 0.0, true, 1.0), g_bChatSoundsAllowBots);
    bind_pcvar_float(create_cvar("chat_sounds_min_delay", "8.0", FCVAR_NONE, "Minimum delay in seconds between played sounds", true, 0.0), g_fChatSoundsMinDelay);

    g_iPluginFlags = plugin_flags();

    AutoExecConfig();
}

public plugin_cfg() {
    g_iTrieExpectedSounds = TrieCreate();
    g_aExpectedModels = ArrayCreate(MAX_RESOURCE_PATH_LENGTH);
    
    new szFilepath[MAX_RESOURCE_PATH_LENGTH];
    get_localinfo("amxx_configsdir", szFilepath, charsmax(szFilepath));
    add(szFilepath, charsmax(szFilepath), "/peruhl_precacher.ini");
    read_ini_file(szFilepath);
    
    if (g_bChatSoundsEnabled) {
        register_dictionary("peruhl_precacher.txt");

        if (g_iPluginFlags & AMX_FLAG_DEBUG)
            server_print("[DEBUG] %s::plugin_cfg() - Plugin is enabled.", __BINARY__);

        register_clcmd("say /sounds", "print_all_sounds");
        register_clcmd("say /disable_sounds", "disable_sounds_for_player");
        register_clcmd("say /enable_sounds", "enable_sounds_for_player");
        register_clcmd("say_team /disable_sounds", "disable_sounds_for_player");
        register_clcmd("say_team /enable_sounds", "enable_sounds_for_player");
        
        register_clcmd("say", "handle_say");
        register_clcmd("say_team", "handle_say");
    } else {
        pause("ad");
    }
}

public client_putinserver(iPlayer) {
    g_bPlayerSoundsEnabled[iPlayer] = true;

    if (g_bChatSoundsEnabled) {
        set_task(10.0, "show_advertisement", iPlayer);
    }
}

public client_disconnected(iPlayer) {
    g_bPlayerSoundsEnabled[iPlayer] = false;
}

public read_ini_file(const szFilepath[]) {
    if (g_iPluginFlags & AMX_FLAG_DEBUG)
        server_print("[DEBUG] %s::read_ini_file() - Reading .ini file: %s", __BINARY__, szFilepath);

    new INIParser:hParser = INI_CreateParser();

    INI_SetReaders(hParser, "read_ini_keyvalue", "read_ini_new_section");
    INI_ParseFile(hParser, szFilepath);
    INI_DestroyParser(hParser);

    new TrieIter:hIterator = TrieIterCreate(g_iTrieExpectedSounds); {
        new szKey[32], szValue[MAX_RESOURCE_PATH_LENGTH];
        new Array:hInvalidKeys = ArrayCreate(charsmax(szKey));
        while (!TrieIterEnded(hIterator)) {
            TrieIterGetKey(hIterator, szKey, charsmax(szKey));
            TrieIterGetString(hIterator, szValue, charsmax(szValue));

            if (file_exists(szValue)) {
                if (g_iPluginFlags & AMX_FLAG_DEBUG) {
                    server_print("[DEBUG] %s::read_ini_file() - Precaching sound ^"%s^" with keyword %s", __BINARY__, szValue, szKey);
                }

                engfunc(EngFunc_PrecacheGeneric, szValue);
            } else {
                server_print("[WARNING] Sound file ^"%s^" doesn't exist, not precaching and skipping it.", szValue);
                ArrayPushString(hInvalidKeys, szKey);
            }
            
            TrieIterNext(hIterator);
        }
        TrieIterDestroy(hIterator);

        for (new i = 0; i < ArraySize(hInvalidKeys); i++) {
            ArrayGetString(hInvalidKeys, i, szKey, charsmax(szKey));
            TrieDeleteKey(g_iTrieExpectedSounds, szKey);
        }
        ArrayDestroy(hInvalidKeys);
    }

    new szModelPath[MAX_RESOURCE_PATH_LENGTH];
    for (new i = 0; i < ArraySize(g_aExpectedModels); i++) {
        ArrayGetString(g_aExpectedModels, i, szModelPath, charsmax(szModelPath));

        if (!strlen(szModelPath)) {
            continue;
        }

        if (file_exists(szModelPath)) {
            if (g_iPluginFlags & AMX_FLAG_DEBUG) {
                server_print("[DEBUG] %s::read_ini_file() - Precaching model ^"%s^"", __BINARY__, szModelPath);
            }

            engfunc(EngFunc_PrecacheModel, szModelPath);

            new szModelBase[MAX_RESOURCE_PATH_LENGTH], szPreviewPath[MAX_RESOURCE_PATH_LENGTH];
            get_file_without_extension(szModelPath, szModelBase, charsmax(szModelBase));
            format(szPreviewPath, charsmax(szPreviewPath), "%s.bmp", szModelBase);

            if (file_exists(szPreviewPath)) {
                if (g_iPluginFlags & AMX_FLAG_DEBUG) {
                    server_print("[DEBUG] %s::read_ini_file() - Precaching model preview ^"%s^"", __BINARY__, szPreviewPath);
                }

                engfunc(EngFunc_PrecacheGeneric, szPreviewPath);
            }
        } else {
            server_print("[WARNING] Model file ^"%s^" doesn't exist, not precaching and skipping it.", szModelPath);
        }
    }
}

public read_ini_new_section(INIParser:hHandle, const szSection[], bool:bInvalidTokens, bool:bCloseBracket) {
    if (!bCloseBracket) return false;

    if (equal(szSection, "sounds")) {
        g_hCurrentSection = SECTION_SOUNDS;
        return true;
    }

    if (equal(szSection, "models")) {
        g_hCurrentSection = SECTION_MODELS;
        return true;
    }

    return false;
}
    
public read_ini_keyvalue(INIParser:hHandle, const szKey[], const szValue[], bool:bInvalidTokens, bool:bEqualToken, bool:bQuotes, iCurrentToken) {
    if (g_hCurrentSection == SECTION_SOUNDS) {
        TrieSetString(g_iTrieExpectedSounds, szKey, szValue);
    } else if (g_hCurrentSection == SECTION_MODELS) {
        new szModelPath[MAX_RESOURCE_PATH_LENGTH];

        // In INI parser, lines like "foo/bar.mdl" arrive as key with empty value.
        if (strlen(szValue)) {
            copy(szModelPath, charsmax(szModelPath), szValue);
        } else {
            copy(szModelPath, charsmax(szModelPath), szKey);
        }

        trim(szModelPath);
        if (strlen(szModelPath)) {
            ArrayPushString(g_aExpectedModels, szModelPath);
        }
    }

    return true;
}

public print_all_sounds(iPlayer) {
    new szMotd[2048], szKey[32], ilen;
    ilen = format(szMotd, charsmax(szMotd), "%l^n", "SOUNDS_LIST_TITLE");
    new bool:bFirstSound = true;

    new TrieIter:hIterator = TrieIterCreate(g_iTrieExpectedSounds); {
        while (!TrieIterEnded(hIterator)) {
            TrieIterGetKey(hIterator, szKey, charsmax(szKey));

            if (bFirstSound) {
                ilen += format(szMotd[ilen], charsmax(szMotd) - ilen, "%s", szKey);
                bFirstSound = false;
            } else {
                ilen += format(szMotd[ilen], charsmax(szMotd) - ilen, ", %s", szKey);
            }

            TrieIterNext(hIterator);
        }
        TrieIterDestroy(hIterator);
    }

    show_motd(iPlayer, szMotd);

    return PLUGIN_CONTINUE;
}

public disable_sounds_for_player(iPlayer) {
    if (!g_bPlayerSoundsEnabled[iPlayer]) {
        client_print(iPlayer, print_chat, "%l", "SOUNDS_ALREADY_DISABLED");
        return PLUGIN_HANDLED;
    }

    g_bPlayerSoundsEnabled[iPlayer] = false;
    client_print(iPlayer, print_chat, "%l", "SOUNDS_DISABLED");
    return PLUGIN_HANDLED;
}

public enable_sounds_for_player(iPlayer) {
    if (g_bPlayerSoundsEnabled[iPlayer]) {
        client_print(iPlayer, print_chat, "%l", "SOUNDS_ALREADY_ENABLED");
        return PLUGIN_HANDLED;
    }

    g_bPlayerSoundsEnabled[iPlayer] = true;
    client_print(iPlayer, print_chat, "%l", "SOUNDS_ENABLED");
    return PLUGIN_HANDLED;
}

public handle_say(iPlayer) {
    if (!g_bChatSoundsEnabled) return PLUGIN_CONTINUE;
    if (!g_bChatSoundsAllowBots && is_user_bot(iPlayer)) return PLUGIN_CONTINUE;

    new message[MESSAGE_LENGTH];
    read_args(message, charsmax(message));
    remove_quotes(message);

    new bool:bIsSoundKey = bool:TrieKeyExists(g_iTrieExpectedSounds, message);

    if (bIsSoundKey) {
        if (!g_bPlayerSoundsEnabled[iPlayer]) {
            return PLUGIN_CONTINUE;
        }

        new Float:fCurrentGameTime = get_gametime();
        if (fCurrentGameTime < g_fNextAllowedSoundTime) {
            if (g_iPluginFlags & AMX_FLAG_DEBUG)
                server_print("[DEBUG] %s::handle_say() - Sound key ignored due to cooldown (remaining %.2f sec)", __BINARY__, g_fNextAllowedSoundTime - fCurrentGameTime);

            return PLUGIN_CONTINUE;
        }

        new szSound[MAX_RESOURCE_PATH_LENGTH];
        TrieGetString(g_iTrieExpectedSounds, message, szSound, charsmax(szSound));

        if (g_iPluginFlags & AMX_FLAG_DEBUG)
            server_print("[DEBUG] %s::handle_say() - Player %d said a sound key: %s, playing sound: %s", __BINARY__, iPlayer, message, szSound);

        play_sound_to_all(szSound);
        g_fNextAllowedSoundTime = fCurrentGameTime + g_fChatSoundsMinDelay;
    }

    return PLUGIN_CONTINUE;
}

public play_sound_to_all(const szSound[]) {
    new iPlayers[MAX_PLAYERS], iNumPlayers;
    get_players(iPlayers, iNumPlayers);

    new iPlayer;
    for (new i; i < iNumPlayers; i++) {
        iPlayer = iPlayers[i];
        if (!g_bChatSoundsAllowBots && is_user_bot(iPlayer)) continue;
        if (!g_bPlayerSoundsEnabled[iPlayer]) continue;

        new szFileExtension[16];
        get_file_extension(szSound, szFileExtension, charsmax(szFileExtension));

        if (equali(szFileExtension, "mp3")) {
            client_cmd(iPlayer, "mp3 play ^"%s^"", szSound);
        } else {
            client_cmd(iPlayer, "spk ^"%s^"", szSound);
        }
    }
}

public show_advertisement(iPlayer) {
    client_print(iPlayer, print_chat, "%l", "JOIN_ADVERTISEMENT_1");
    client_print(iPlayer, print_chat, "%l", "JOIN_ADVERTISEMENT_2");
}

stock get_file_extension(const szFilepath[], szFile[], iMax) {
	new len = strlen(szFilepath);
	while ((--len >= 0) && (szFilepath[len] != '/') && (szFilepath[len] != '.')) { }
	copy(szFile, iMax, szFilepath[len + 1]);
	return;
}

stock get_file_without_extension(const szFilepath[], szFile[], iMax) {
	new len = strlen(szFilepath);
	while ((--len >= 0) && (szFilepath[len] != '/') && (szFilepath[len] != '.')) { }

	if (len < 0 || szFilepath[len] == '/') {
		copy(szFile, iMax, szFilepath);
		return;
	}

	new i;
	for (i = 0; i < len && i < iMax - 1; i++) {
		szFile[i] = szFilepath[i];
	}
	szFile[i] = EOS;
}