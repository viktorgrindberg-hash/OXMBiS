-- Players.lua: what drops in The Barrow Deeps, and a first snapshot of who has what on OXM.
-- A newer snapshot is pasted in game with /oxm, see "Hamta fran OXM.html" in this folder.
local _, ns = ...

-- Drops from the dungeon journal plus OXM's sources. Tier tokens count as the pieces they turn into (Loot.lua).
ns.BarrowItems = {
	18204, 269027, 276786, 278499, 278555, 278556, 278607, 278611, 278613, 278614, 278615, 278616,
	278655, 278656, 278657, 278658, 278659, 278660, 278661, 278662, 278663, 278664, 278665, 278666,
	278667, 278668, 278669, 278670, 278671, 278678, 278685, 278913, 278914, 278915, 278916, 278917,
	278918, 278919, 278920, 278921, 278923, 278924, 278926, 278927, 278928, 278929, 278930, 278931,
	278932, 278933, 278934, 278935, 278936, 278937, 278938, 278939, 278940, 278941, 278942, 278943,
	278944, 278945, 278946, 278947, 278948, 278951, 278957, 278958, 278959, 278960, 278961, 278962,
	278963, 278964, 278965, 278966, 278967, 278968, 278969, 278970, 278971, 278973, 278974, 278975,
	278976, 278977, 278978, 278979, 278980, 278981, 278985, 278986, 278987, 278988, 279034, 279035,
	279036, 279037, 279038, 279039, 279493, 279494, 279495, 279496, 279497, 279498, 279499, 279503,
	279512, 280451, 280453, 280573, 280872, 280875, 280893, 280895, 280899, 280901, 280905, 280907,
	280913, 280915, 280925, 280933, 280940, 280952, 280954, 280965, 280971, 280989, 280991,
}

-- "OXM1;date;Name:Spec:item,item;...;END". Only pieces on the player's own OXM list are in here.
ns.PlayerSnapshot = "OXM1;2026-12-26;Hasse Halfpipe:Restoration:278947;Mulj Supreme:Holy:278667;Helig Herre:Fire:;Majjk Hunt:Arcane:;Gosu Elite:Balance:;Mango Mirre:Fury:;Max Xll:Restoration:;Kaffe Mmgott:Assassination:278965;Tarm Jävel:Combat:;Lil Chubbs:Protection:280899;Orodreth Elanesse:Fury:;Dr Wallabruh:Fire:;Freshasfeck Gudfadern:Protection:278927;Meta Frozen:Frost:;Skyltdockan Likgiltig:Subtlety:;Fröken Högér:Affliction:;Nordman Lock:Affliction:;Dr Nihn:Shadow:;Obi Huggarygg:Assassination:278670;Elowen Ironhowl:Marksmanship:;Idkfa Iddqd:Destruction:;Max Imusan:Guardian:;Jarma Warrior:Arms:;Allofthethem Priest:Holy:;Main Carry:Protection:;Fyrdubbel California:Restoration:278664;Ombawewe Usas:Fury:;Slurp Thwap:BeastMastery:;Yelles Prälle:Holy:280913;Keta Lar:Protection:;Jarma Jarmare:Elemental:278931;Doktor Visslo:Holy:;Jorr Kek:Balance:;Skugg Prästn:Shadow:278971,278615;Chicaca Thefabulous:Combat:;Jette Snell:Protection:;Harald Karlstark:Retribution:;Milky Bingbong:Restoration:;Slow Fatigue:Affliction:;Stompe Skogsjägare:Marksmanship:;Holy Mohlly:Holy:;Sheriffen Warrior:Fury:;Mulj Maskinen:Arms:;Mr Jinxed:Fury:278933;Fanni Kapish:BeastMastery:;Afrilfelset Ironbark:Restoration:;Zebra Fisken:Fury:278555;Arbeter Moownedyou:Feral:;Creedence Clearwater:Fire:280451;Lasse Bb:Restoration:;Skooby Doo:Restoration:;Harry Haffa:Enhancement:;Mad Swag:Restoration:;Orre Pp:Discipline:;Nordman Druid:Balance:;Fistlisa Tarmshock:Enhancement:;Vilsen Bågskytt:Marksmanship:;Maximum Xll:Fire:;Cren Pala:Holy:;Nighguy Noll:BeastMastery:;Swe Den:Arcane:;Katt Apult:Marksmanship:;Kontra Grimm:Fury:;Pelle Tandlos:Guardian:278936;Shimmerfly Drood:Guardian:;Iddqd Idclev:Holy:;Powdan Totem:Enhancement:;Yino Sheanne:Marksmanship:;Stompe Solknekt:Retribution:;Sushi Kinesen:Fury:;END"
