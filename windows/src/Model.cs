using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Spindle;

internal static class Json
{
    public static readonly JsonSerializerOptions Options = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        WriteIndented = true,
    };
}

/// Everything you can change from the menu. Keys match the scene's (web/catalog.js).
internal sealed class Settings
{
    public string Scene { get; set; } = "desk";
    public string Background { get; set; } = "evening";
    public string Deck { get; set; } = "walnut";
    public string Desk { get; set; } = "match";
    public string Lamp { get; set; } = "orange";
    public double LampX { get; set; } = 0.87;
    public double LampY { get; set; } = 0.617;
    public double LampScale { get; set; } = 1;
    public string CoverMode { get; set; } = "floating";
    public double CoverX { get; set; } = 0.17;
    public double CoverY { get; set; } = 0.76;
    public double PileX { get; set; } = 0.83;
    public double PileY { get; set; } = 0.84;
    public bool ShowLyrics { get; set; } = true;
    public string? CustomImage { get; set; }          // file in the pictures folder
    public bool BehindIcons { get; set; } = true;     // draw under the desktop icons (off = over them)

    public static double ClampLampScale(double s) => Math.Min(Math.Max(s, 0.3), 1.6);
}

internal sealed class WallItem
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string Kind { get; set; } = "artist";      // artist | album | image
    public string? Ref { get; set; }                  // poster id, or picture file name
    public string? Title { get; set; }                // album title
    public string? Artist { get; set; }               // album artist
    public double X { get; set; }
    public double Y { get; set; }
    public double Tilt { get; set; }

    [JsonIgnore]
    public string Label => Kind switch
    {
        "artist" => Catalog.PosterName(Ref ?? ""),
        "album" => $"{Title} — {Artist}",
        _ => Ref ?? "Picture",
    };
}

internal sealed class HistoryEntry
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string Title { get; set; } = "";
    public string Artist { get; set; } = "";
    public string Album { get; set; } = "";
    public string Source { get; set; } = "";
    public DateTime PlayedAt { get; set; } = DateTime.Now;
    public string? ArtFile { get; set; }
}

/// The choices offered in the menu, in the same words as the Mac app.
internal static class Catalog
{
    public static readonly (string Key, string Name)[] Scenes = { ("desk", "Desk"), ("topdown", "Top Down") };

    public static readonly (string Key, string Name)[] Backgrounds =
    {
        ("evening", "Warm Evening"), ("midnight", "Midnight Blue"), ("sage", "Sage Green"), ("rose", "Dusty Rose"),
        ("daylight", "Daylight"), ("wallpaper", "My Wallpaper"), ("custom", "Custom Image"),
    };

    public static readonly (string Key, string Name)[] Decks =
    {
        ("walnut", "Walnut"), ("black", "Matte Black"), ("white", "Arctic White"), ("silver", "Brushed Silver"), ("teal", "Retro Teal"),
    };

    public static readonly (string Key, string Name)[] Desks =
    {
        ("match", "Match Background"), ("walnut", "Walnut"), ("oak", "Light Oak"), ("cherry", "Cherry"),
        ("ebony", "Ebony"), ("white", "Painted White"), ("green", "Painted Green"),
    };

    public static readonly (string Key, string Name)[] Lamps =
    {
        ("orange", "Orange Mushroom"), ("mushroom", "Modern Dome"), ("globe", "Opal Globe"), ("classic", "Classic Glass"),
    };

    public static readonly (string Name, double Scale)[] LampSizes =
    {
        ("Tiny", 0.45), ("Small", 0.65), ("Medium", 0.82), ("Normal", 1), ("Large", 1.25),
    };

    public static readonly (string Key, string Name)[] CoverModes =
    {
        ("floating", "Floating"), ("standing", "Standing on the Desk"), ("flat", "Lying Flat"), ("stand", "On a Stand"),
    };

    public static readonly (string Id, string Name)[] Posters =
    {
        ("pinkfloyd", "Pink Floyd"), ("ledzeppelin", "Led Zeppelin"), ("beatles", "The Beatles"), ("bowie", "David Bowie"),
        ("fleetwood", "Fleetwood Mac"), ("queen", "Queen"), ("nirvana", "Nirvana"), ("radiohead", "Radiohead"),
        ("daftpunk", "Daft Punk"), ("marley", "Bob Marley"), ("prince", "Prince"), ("mj", "Michael Jackson"),
        ("stones", "The Rolling Stones"), ("hendrix", "Jimi Hendrix"), ("doors", "The Doors"), ("amy", "Amy Winehouse"),
        ("kendrick", "Kendrick Lamar"), ("arctic", "Arctic Monkeys"),
    };

    public static string PosterName(string id)
    {
        foreach (var p in Posters) if (p.Id == id) return p.Name;
        return id;
    }

    public static readonly (string Title, string Artist)[] Albums =
    {
        ("The Dark Side of the Moon", "Pink Floyd"), ("Wish You Were Here", "Pink Floyd"), ("The Wall", "Pink Floyd"),
        ("Led Zeppelin IV", "Led Zeppelin"), ("Abbey Road", "The Beatles"),
        ("Sgt. Pepper's Lonely Hearts Club Band", "The Beatles"),
        ("The Rise and Fall of Ziggy Stardust and the Spiders from Mars", "David Bowie"),
        ("Rumours", "Fleetwood Mac"), ("A Night at the Opera", "Queen"), ("Nevermind", "Nirvana"),
        ("OK Computer", "Radiohead"), ("Random Access Memories", "Daft Punk"), ("Legend", "Bob Marley & The Wailers"),
        ("Purple Rain", "Prince"), ("Thriller", "Michael Jackson"), ("Sticky Fingers", "The Rolling Stones"),
        ("Electric Ladyland", "The Jimi Hendrix Experience"), ("The Doors", "The Doors"),
        ("Back to Black", "Amy Winehouse"), ("good kid, m.A.A.d city", "Kendrick Lamar"), ("AM", "Arctic Monkeys"),
        ("Currents", "Tame Impala"), ("Kind of Blue", "Miles Davis"), ("After Hours", "The Weeknd"),
        ("Demon Days", "Gorillaz"),
    };
}
