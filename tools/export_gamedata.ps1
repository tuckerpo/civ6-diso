# Exports the rules database the game wrote on its last launch to a Lua table for tests/leaders.lua.
param([Parameter(Mandatory)] [string]$Output)
$ErrorActionPreference = 'Stop'

Add-Type @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class GameDatabase
{
    const string Library = "winsqlite3.dll";
    [DllImport(Library)] static extern int sqlite3_open_v2(byte[] file, out IntPtr db, int flags, IntPtr vfs);
    [DllImport(Library)] static extern int sqlite3_prepare_v2(IntPtr db, byte[] sql, int length, out IntPtr statement, IntPtr tail);
    [DllImport(Library)] static extern int sqlite3_step(IntPtr statement);
    [DllImport(Library)] static extern int sqlite3_finalize(IntPtr statement);
    [DllImport(Library)] static extern int sqlite3_column_count(IntPtr statement);
    [DllImport(Library)] static extern int sqlite3_column_type(IntPtr statement, int column);
    [DllImport(Library)] static extern IntPtr sqlite3_column_text(IntPtr statement, int column);
    [DllImport(Library)] static extern IntPtr sqlite3_column_name(IntPtr statement, int column);
    [DllImport(Library)] static extern IntPtr sqlite3_column_decltype(IntPtr statement, int column);

    const int ReadOnly = 1, Row = 100, Integer = 1, Float = 2, Null = 5;
    static IntPtr db;

    static byte[] Encode(string text) { return Encoding.UTF8.GetBytes(text + "\0"); }

    static string Decode(IntPtr text)
    {
        if (text == IntPtr.Zero) return "";
        var bytes = new List<byte>();
        for (int i = 0; Marshal.ReadByte(text, i) != 0; i++) bytes.Add(Marshal.ReadByte(text, i));
        return Encoding.UTF8.GetString(bytes.ToArray());
    }

    static string Quote(string text)
    {
        return "\"" + text.Replace("\\", "\\\\").Replace("\"", "\\\"").Replace("\r", "").Replace("\n", "\\n") + "\"";
    }

    public static void Open(string file)
    {
        if (sqlite3_open_v2(Encode(file), out db, ReadOnly, IntPtr.Zero) != 0) throw new IOException("Cannot open " + file);
    }

    public static void Write(string table, TextWriter output)
    {
        IntPtr statement;
        if (sqlite3_prepare_v2(db, Encode("SELECT * FROM \"" + table + "\""), -1, out statement, IntPtr.Zero) != 0) return;
        output.Write("[" + Quote(table) + "] = {\n");
        while (sqlite3_step(statement) == Row)
        {
            output.Write("{");
            for (int i = 0; i < sqlite3_column_count(statement); i++)
            {
                int type = sqlite3_column_type(statement, i);
                if (type == Null) continue;
                string value = Decode(sqlite3_column_text(statement, i));
                if (Decode(sqlite3_column_decltype(statement, i)).ToUpper().StartsWith("BOOL")) value = value == "0" ? "false" : "true";
                else if (type != Integer && type != Float) value = Quote(value);
                output.Write("[" + Quote(Decode(sqlite3_column_name(statement, i))) + "]=" + value + ",");
            }
            output.Write("},\n");
        }
        output.Write("},\n");
        sqlite3_finalize(statement);
    }
}
'@

$database = "$env:LOCALAPPDATA\Firaxis Games\Sid Meier's Civilization VI\Cache\DebugGameplay.sqlite"
if (-not (Test-Path $database)) { throw 'No game database found; start a game once first.' }

[GameDatabase]::Open($database)
$writer = New-Object IO.StreamWriter($Output, $false, (New-Object Text.UTF8Encoding($false)))
$writer.Write("return {`n")
'Yields', 'Terrains', 'Features', 'Features_XP2', 'Improvements', 'Resources', 'Technologies', 'Civics', 'Beliefs',
'Buildings', 'Districts', 'Districts_XP2', 'DistrictReplaces', 'Adjacency_YieldChanges', 'District_Adjacencies',
'ExcludedAdjacencies', 'ExcludedDistricts', 'MutuallyExclusiveDistricts', 'DynamicModifiers', 'Modifiers',
'ModifierArguments', 'TraitModifiers', 'BeliefModifiers', 'BuildingModifiers', 'LeaderTraits', 'CivilizationTraits',
'CivilizationLeaders', 'Civilizations', 'District_ValidTerrains', 'District_RequiredFeatures',
'RequirementSetRequirements', 'RequirementArguments',
'Improvement_Adjacencies', 'Improvement_ValidTerrains', 'Improvement_ValidFeatures', 'Improvement_ValidAdjacentTerrains',
'ImprovementModifiers', 'Requirements', 'RequirementSets', 'TypeTags',
'Adjacent_AppealYieldChanges', 'AppealHousingChanges' |
    ForEach-Object { [GameDatabase]::Write($_, $writer) }
$writer.Write("}`n")
$writer.Close()
