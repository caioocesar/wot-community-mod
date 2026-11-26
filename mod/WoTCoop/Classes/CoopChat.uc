// Original work for the WheelOfTimeMod project (Milestone 4.7.2).
// The chat's slash commands: an explicit registry (data rows below) parsed here and routed through the same server
// functions the keys and menus use (ChannelerInfo.ServerWeave / ServerEmbrace / ServerInvite ..., CoopHUD's own execs), so
// every rule - Power, cooldowns, the Source, circles, targets - is checked by the server exactly as for a key press.
// Nothing typed is ever passed to the engine's console: there is no path from chat text to ConsoleCommand, and anything
// not in the registry is refused. Docs: docs/research/CHAT_AND_COMMANDS_M472.md.
class CoopChat extends Object;

const NCMD = 12;
const NCAST = 12;

// commands (name, aliases separated by spaces, usage, what it does)
var string CmdNames[12], CmdAliases[12], CmdUsage[12], CmdHelp[12];
// weaves for /cast (name, aliases, server class; "" class = a special path)
var string CastNames[12], CastAliases[12];
var name CastClass[12];

static function bool Matches(string Word, string Name, string Aliases)
{
	local string A;
	local int Sp;

	Word = Caps(Word);
	if (Word == Caps(Name))
		return true;
	Aliases = Caps(Aliases);
	while (Aliases != "")
	{
		Sp = InStr(Aliases, " ");
		if (Sp < 0)
		{
			A = Aliases;
			Aliases = "";
		}
		else
		{
			A = Left(Aliases, Sp);
			Aliases = Mid(Aliases, Sp + 1);
		}
		if (A == Word)
			return true;
	}
	return false;
}

static function int FindCommand(string Word)
{
	local int i;

	for (i = 0; i < NCMD; i++)
		if (default.CmdNames[i] != "" && Matches(Word, default.CmdNames[i], default.CmdAliases[i]))
			return i;
	return -1;
}

static function int FindCast(string Word)
{
	local int i;

	for (i = 0; i < NCAST; i++)
		if (default.CastNames[i] != "" && Matches(Word, default.CastNames[i], default.CastAliases[i]))
			return i;
	return -1;
}

// split "word rest..." (leading spaces dropped)
static function string FirstWord(string S, out string Rest)
{
	local int Sp;

	while (Left(S, 1) == " ")
		S = Mid(S, 1);
	Sp = InStr(S, " ");
	if (Sp < 0)
	{
		Rest = "";
		return S;
	}
	Rest = Mid(S, Sp + 1);
	while (Left(Rest, 1) == " ")
		Rest = Mid(Rest, 1);
	return Left(S, Sp);
}

// Run a line that starts with "/". Returns the feedback for the local chat ("" when the server answers itself).
static function string Run(CoopHUD H, string Line)
{
	local string W, Rest, Arg, Rest2;
	local int c, k;
	local ChannelerInfo M;

	M = H.Mine;
	if (M == None)
		return "Not in a co-op game.";
	W = FirstWord(Mid(Line, 1), Rest);
	c = FindCommand(W);
	if (c < 0)
		return "Unknown command /" $ W $ " - /help lists them.";
	switch (default.CmdNames[c])
	{
		case "help":
			return HelpText(Rest);
		case "cast":
			Arg = FirstWord(Rest, Rest2);
			if (Arg == "")
				return "Usage: " $ default.CmdUsage[c] $ " - weaves: " $ CastList();
			k = FindCast(Arg);
			if (k < 0)
				return "Unknown weave '" $ Arg $ "' - weaves: " $ CastList();
			if (default.CastClass[k] == 'Balefire')
				M.ServerBalefire(true);
			else
				M.ServerWeave(default.CastClass[k]);
			return "";		// the server answers (a refusal shows in the chat and on the HUD)
		case "stop":
			Arg = FirstWord(Rest, Rest2);
			if (Arg == "" || Matches(Arg, "balefire", "fogodevastador"))
				M.ServerBalefire(false);
			if (Arg == "" || Matches(Arg, "firestream", "stream fire"))
				M.ServerFireRelease();
			if (Arg != "" && !Matches(Arg, "balefire", "fogodevastador") && !Matches(Arg, "firestream", "stream fire"))
				return "Usage: /stop [balefire|firestream] - nothing else is sustained.";
			return "";
		case "embrace":
			M.ServerEmbrace(true);
			return "";
		case "release":
			M.ServerEmbrace(false);
			return "";
		case "circle":
			Arg = FirstWord(Rest, Rest2);
			if (!(Arg ~= "invite" || Arg ~= "accept" || Arg ~= "decline" || Arg ~= "leave" || Arg ~= "release" || Arg ~= "pass" || Arg ~= "cast"))
				return "Usage: " $ default.CmdUsage[c];
			if ((Arg ~= "invite" || Arg ~= "pass") && Rest2 == "")
				return "Usage: /circle " $ Caps(Arg) $ " <player>";
			H.Circle(Arg $ " " $ Rest2);
			return "";
		case "team":
			if (Rest == "")
				return "Usage: " $ default.CmdUsage[c];
			M.ServerChat(Rest, 1, "");
			return "";
		case "circlechat":
			if (Rest == "")
				return "Usage: " $ default.CmdUsage[c];
			M.ServerChat(Rest, 2, "");
			return "";
		case "w":
			Arg = FirstWord(Rest, Rest2);
			if (Arg == "" || Rest2 == "")
				return "Usage: " $ default.CmdUsage[c];
			M.ServerChat(Rest2, 3, Arg);
			return "";
		case "say":
			if (Rest == "")
				return "Usage: " $ default.CmdUsage[c];
			M.ServerChat(Rest, 0, "");
			return "";
		case "chat":
			Arg = FirstWord(Rest, Rest2);
			if (Arg ~= "opacity")
			{
				H.SetChatOpacity(float(Rest2));
				return "Chat opacity " $ int(100 * H.ChatOpacity) $ "%.";
			}
			if (Arg ~= "clear")
			{
				H.ClearChat();
				return "";
			}
			return "Usage: " $ default.CmdUsage[c];
		case "who":
			return H.WhoText();
	}
	return "Unknown command /" $ W $ ".";
}

static function string CastList()
{
	local int i;
	local string S;

	for (i = 0; i < NCAST; i++)
		if (default.CastNames[i] != "")
		{
			if (S != "")
				S = S $ ", ";
			S = S $ default.CastNames[i];
		}
	return S;
}

static function string HelpText(string Topic)
{
	local int i, c;
	local string S;

	if (Topic != "")
	{
		c = FindCommand(Topic);
		if (c >= 0)
			return default.CmdUsage[c] $ " - " $ default.CmdHelp[c];
		if (Topic ~= "cast")
			return "Weaves: " $ CastList();
	}
	for (i = 0; i < NCMD; i++)
		if (default.CmdNames[i] != "")
		{
			if (S != "")
				S = S $ "   ";
			S = S $ "/" $ default.CmdNames[i];
		}
	return "Commands: " $ S $ "   (/help <command> for one)";
}

// Tab: the longest completion of the word being typed - a command, a weave after /cast, a player after /w or /circle invite.
// Players: every channeler's name (Names, separated by spaces). Returns the completed line (unchanged if nothing fits).
static function string Complete(string Line, string Names, out string Hint)
{
	local string W, Rest, Arg, Rest2, Head;
	local int c;

	Hint = "";
	if (Left(Line, 1) != "/")
		return Line;
	W = FirstWord(Mid(Line, 1), Rest);
	if (InStr(Mid(Line, 1), " ") < 0)
		return "/" $ CompleteWord(W, AllCommandWords(), Hint) $ SpaceIfOne(Hint);
	c = FindCommand(W);
	if (c < 0)
		return Line;
	Arg = FirstWord(Rest, Rest2);
	Head = "/" $ W $ " ";
	if (default.CmdNames[c] == "cast" && InStr(Rest, " ") < 0)
		return Head $ CompleteWord(Arg, AllCastWords(), Hint);
	if (default.CmdNames[c] == "stop" && InStr(Rest, " ") < 0)
		return Head $ CompleteWord(Arg, "balefire firestream", Hint);
	if (default.CmdNames[c] == "w" && InStr(Rest, " ") < 0)
		return Head $ CompleteWord(Arg, Names, Hint) $ SpaceIfOne(Hint);
	if (default.CmdNames[c] == "circle")
	{
		if (InStr(Rest, " ") < 0)
			return Head $ CompleteWord(Arg, "invite accept decline leave release pass cast", Hint) $ SpaceIfOne(Hint);
		if ((Arg ~= "invite" || Arg ~= "pass") && InStr(Rest2, " ") < 0)
			return Head $ Arg $ " " $ CompleteWord(Rest2, Names, Hint);
	}
	return Line;
}

static function string SpaceIfOne(string Hint)
{
	if (Hint == "")
		return " ";
	return "";
}

static function string AllCommandWords()
{
	local int i;
	local string S;

	for (i = 0; i < NCMD; i++)
		if (default.CmdNames[i] != "")
			S = S $ default.CmdNames[i] $ " ";
	return S;
}

static function string AllCastWords()
{
	local int i;
	local string S;

	for (i = 0; i < NCAST; i++)
		if (default.CastNames[i] != "")
			S = S $ default.CastNames[i] $ " " $ default.CastAliases[i] $ " ";
	return S;
}

// the longest common completion of Prefix among the space-separated Words; Hint lists them when several fit
static function string CompleteWord(string Prefix, string Words, out string Hint)
{
	local string Wd, Best, Rest;
	local int n, i;

	Hint = "";
	while (Words != "")
	{
		Wd = FirstWord(Words, Rest);
		Words = Rest;
		if (Wd == "" || !(Left(Caps(Wd), Len(Prefix)) == Caps(Prefix)))
			continue;
		n++;
		if (n == 1)
			Best = Wd;
		else
		{
			i = 0;
			while (i < Min(Len(Best), Len(Wd)) && Caps(Mid(Best, i, 1)) == Caps(Mid(Wd, i, 1)))
				i++;
			Best = Left(Best, i);
		}
		if (n <= 8)
			Hint = Hint $ Wd $ "  ";
	}
	if (n == 0)
	{
		Hint = "(no match)";
		return Prefix;
	}
	if (n == 1)
		Hint = "";
	return Best;
}

defaultproperties
{
	CmdNames(0)="help"
	CmdAliases(0)="? ajuda"
	CmdUsage(0)="/help [command]"
	CmdHelp(0)="lists the commands"
	CmdNames(1)="cast"
	CmdAliases(1)="c lancar"
	CmdUsage(1)="/cast <weave>"
	CmdHelp(1)="weaves a weave as its key would (Power, cooldowns and the Source checked by the server)"
	CmdNames(2)="stop"
	CmdAliases(2)="parar"
	CmdUsage(2)="/stop [balefire|firestream]"
	CmdHelp(2)="ends a sustained weave"
	CmdNames(3)="embrace"
	CmdAliases(3)="abracar"
	CmdUsage(3)="/embrace"
	CmdHelp(3)="embraces the Source"
	CmdNames(4)="release"
	CmdAliases(4)="soltar"
	CmdUsage(4)="/release"
	CmdHelp(4)="releases the Source"
	CmdNames(5)="circle"
	CmdAliases(5)="circulo"
	CmdUsage(5)="/circle invite <player> | accept | decline | leave | release | pass <player> | cast"
	CmdHelp(5)="circles, with the same consent rules as the keys"
	CmdNames(6)="team"
	CmdAliases(6)="t equipe"
	CmdUsage(6)="/team <message>"
	CmdHelp(6)="a message to the defenders (team chat)"
	CmdNames(7)="w"
	CmdAliases(7)="whisper tell msg"
	CmdUsage(7)="/w <player> <message>"
	CmdHelp(7)="a private message"
	CmdNames(8)="circlechat"
	CmdAliases(8)="cc"
	CmdUsage(8)="/cc <message>"
	CmdHelp(8)="a message to your circle"
	CmdNames(9)="say"
	CmdAliases(9)="s"
	CmdUsage(9)="/say <message>"
	CmdHelp(9)="a message to everyone (as plain text)"
	CmdNames(10)="chat"
	CmdUsage(10)="/chat opacity <0..1> | clear"
	CmdHelp(10)="chat settings"
	CmdNames(11)="who"
	CmdAliases(11)="players"
	CmdUsage(11)="/who"
	CmdHelp(11)="the defenders and their Source"
	CastNames(0)="airlance"
	CastAliases(0)="lance lanca"
	CastClass(0)=CoopWeaveLance
	CastNames(1)="airshield"
	CastAliases(1)="shield escudo"
	CastClass(1)=CoopWeaveShield
	CastNames(2)="earthshockwave"
	CastAliases(2)="shockwave tremor"
	CastClass(2)=CoopWeaveShockwave
	CastNames(3)="waterbind"
	CastAliases(3)="bind prender"
	CastClass(3)=CoopWeaveBind
	CastNames(4)="firestream"
	CastAliases(4)="stream fogo"
	CastClass(4)=CoopWeaveFire
	CastNames(5)="fireball"
	CastAliases(5)="boladefogo"
	CastClass(5)=CoopWeaveFireball
	CastNames(6)="spiritward"
	CastAliases(6)="ward protecao"
	CastClass(6)=CoopWeaveWard
	CastNames(7)="lightorb"
	CastAliases(7)="orb light luz"
	CastClass(7)=CoopWeaveOrb
	CastNames(8)="circlelance"
	CastAliases(8)="circle"
	CastClass(8)=CoopCircleLance
	CastNames(9)="balefire"
	CastAliases(9)="fogodevastador"
	CastClass(9)=Balefire
}
