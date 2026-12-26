import SwiftUI

/// The tools' pictures, drawn by hand in the cub's pixels and colors.
struct ToolIcon: View {
    let tool: Utility, pixel: CGFloat
    @MainActor private static let pictures = Dictionary(uniqueKeysWithValues: Utility.allCases.map { ($0, PetArt.picture(of: $0.art)) })

    var body: some View {
        Image(decorative: Self.pictures[tool]!, scale: 1).resizable().interpolation(.none).frame(width: 14 * pixel, height: 14 * pixel)
    }
}

extension Utility {
    var art: [String] {
        switch self {
        case .currency: [
            "....yyyyyy....",
            "..yywwwwyyya..",
            ".ywwyyyyyyyya.",
            ".ywyyyaayyyya.",
            "yywyyaaaaayyaa",
            "ywyyaayyyyyyaa",
            "ywyyyaaaayyyaa",
            "ywyyyyyyaayyaa",
            "yyyyaaaaayyyaa",
            "yyyyyyaayyyyaa",
            ".yyyyyyyyyyaa.",
            ".yyyyyyyyyyaa.",
            "..yyyyyyyaaa..",
            "....aaaaaa....",
        ]
        case .world: [
            "....wwwwww....",
            "..hhwwwwhhhi..",
            ".hhmmhhhhhhhi.",
            ".hmmmmhhmmhhi.",
            "hhmmmmhhmmmhii",
            "hmmmmhhhmmmmii",
            "hhmmhhhhhmmmii",
            "hhhmmhhhhmmhii",
            "hhhhmmmhhhmhii",
            "hhhhmmmmhhhhii",
            ".hhhmmmhhhhii.",
            ".hhhhmmhhhiii.",
            "..hhwwwwwiii..",
            "....wwwwww....",
        ]
        case .calculator: [
            ".oooooooooooo.",
            "oooooooooooood",
            "ookkkkkkkkkkod",
            "ookkkkkkgkgkod",
            "ookkkkkkgggkod",
            "ookkkkkkkkgkod",
            "oooooooooooood",
            "oossossossoffd",
            "oossossossoffd",
            "oooooooooooood",
            "oossossossohhd",
            "oossossossohhd",
            "oooooooooooood",
            ".dddddddddddd.",
        ]
        case .color: [
            "....oooooo....",
            "..oooooooooo..",
            ".oooffooyyooo.",
            ".oooffooyyoood",
            "oppoooooooommd",
            "oppoooooooommd",
            "oooooooooooood",
            "oiiooooooooood",
            "oiiooookkoood.",
            "ooooookkkkod..",
            ".ollooookkood.",
            ".ollooooooood.",
            "..oooooooodd..",
            "....dddddd....",
        ]
        case .countdown: [
            "...s......s...",
            ".ppsppppppspp.",
            "ppcsccccccsppp",
            "pppppppppppppp",
            "pppppppppppppp",
            "wwwwwwwwwwwwwo",
            "wwddwddwddwwwo",
            "wwddwddwddwwwo",
            "wwwwwwwwwwwwwo",
            "wwddwffffwwwwo",
            "wwddwffffwwwwo",
            "wwwwwffffwwwoo",
            "wwwwwwwwwwwood",
            ".oooooooooood.",
        ]
        case .prompter: [
            ".ssssssssssss.",
            "skkkkkkkkkkkks",
            "skkssssssskkks",
            "skkkkkkkkkkkks",
            "skwwwwwwwwwwks",
            "skwwwwwwwwwwks",
            "skkkkkkkkkkkks",
            "skkkssssssskks",
            "skkkkkkkkkkkks",
            ".ssssssssssss.",
            "......dd......",
            "......dd......",
            "....dddddd....",
            "...ssssssss...",
        ]
        case .mirror: [
            "....yyyyyy....",
            "..yyggggggaa..",
            ".ygggggggggga.",
            ".ygoggggggoga.",
            ".ygopoooopoga.",
            ".ygooooooooga.",
            ".ygokooookoga.",
            ".ygoowppwooga.",
            "..ygooooooga..",
            "...yyggggaa...",
            ".....yyaa.....",
            "......ya......",
            "......ya......",
            "......ya......",
        ]
        case .sound: [
            "......oo......",
            ".....ooo...h..",
            "....oooo....h.",
            "...ooooo.h..h.",
            "ddddoooo..h..h",
            "ddddoooo..h..h",
            "ddddoooo..h..h",
            "ssssoood..h..h",
            "ssssoood..h..h",
            "ssssoood..h..h",
            "...soood.h..h.",
            "....sood....h.",
            ".....sod...h..",
            "......dd......",
        ]
        case .stats: [
            "..........ffff",
            "..........ffff",
            "..........ffff",
            ".....llll.ffff",
            ".....llll.ffff",
            ".....llll.ffff",
            "hhhh.llll.ffff",
            "hhhh.llll.ffff",
            "hhhh.llll.ffff",
            "hhhh.llll.ffff",
            "hhhh.llll.ffff",
            "hhhh.llll.ffff",
            "ssssssssssssss",
            "..............",
        ]
        case .screenTime: [
            ".aaaaaaaaaaaa.",
            ".yyyyyyyyyyyy.",
            "..g........g..",
            "..geeeeeeeeg..",
            "...geeeeeeg...",
            "....geeeeg....",
            ".....geeg.....",
            ".....g.eg.....",
            "....g..e.g....",
            "...g...e..g...",
            "..g..eeee..g..",
            "..geeeeeeeeg..",
            ".yyyyyyyyyyyy.",
            ".aaaaaaaaaaaa.",
        ]
        }
    }
}
