import SwiftUI

/// What a tool or a game looks like, drawn by hand in the cub's pixels and colors.
struct PixelIcon: View {
    let picture: CGImage, pixel: CGFloat

    var body: some View {
        Image(decorative: picture, scale: 1).resizable().interpolation(.none).frame(width: 14 * pixel, height: 14 * pixel)
    }
}

extension Utility {
    var picture: CGImage { Self.pictures[self]! }
    private static let pictures = Dictionary(uniqueKeysWithValues: allCases.map { ($0, PetArt.picture(of: $0.art)) })

    var art: [String] {
        switch self {
        case .prayer: [
            "......y.......",
            "......y.......",
            ".....ghh...y..",
            "....ghhhh..h..",
            "...ghhhhhi.o..",
            "...ghhhhhi.w..",
            "...hhhhhii.w..",
            "....iiiii..w..",
            "..eeeeeeeeee..",
            "..eeekkkeeee..",
            "..eekkkkkeee..",
            "..eekkykkeee..",
            "..eekkykkeee..",
            "wwwwwwwwwwwwww",
        ]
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

extension Activity {
    var picture: CGImage { Self.pictures[self]! }
    private static let pictures = Dictionary(uniqueKeysWithValues: allCases.map { ($0, PetArt.picture(of: $0.art)) })

    var art: [String] {
        switch self {
        case .run: [
            "..........o..o",
            "..........oooo",
            "s.........okok",
            "ss........owpw",
            ".soooosoooooo.",
            "..osoooosooo..",
            "..oooooooooo..",
            ".oo.......ooo.",
            "oo....m.....oo",
            ".....mmn......",
            "....wmmnn.....",
            "...mmmmnnn....",
            "wwwwwwwwwwwwww",
            "oooooooooooood",
        ]
        case .fish: [
            "......ff......",
            ".....ffff....f",
            "...ffffffg..ff",
            "..fffffffgf.ff",
            ".fwkfffffgffff",
            "ffkkfffffgffff",
            "fffffffffgffaa",
            "eeeefffffgf.fa",
            ".eeeeeeefg..aa",
            "..eeeeeef....a",
            "....eee.......",
            "..............",
            ".hhh..hhhh..hh",
            "h...hh....hh..",
        ]
        case .merge: [
            ".iiiii..mmmmm.",
            "iiwwwiimmwwwmm",
            "iiiiwiimmwmwmm",
            "iiwwwiimmwmwmm",
            "iiwiiiimmwmwmm",
            "iiwwwiimmwwwmm",
            ".iiiii..mmmmm.",
            ".fffff..yyyyy.",
            "ffwfwffyykkkyy",
            "ffwfwffyykykyy",
            "ffwwwffyykkkyy",
            "ffffwffyykykyy",
            "ffffwffyykkkyy",
            ".fffff..yyyyy.",
        ]
        case .blocks: [
            "..............",
            "....wls.......",
            "....lls.......",
            "....sss.......",
            ".wlswlswlswhi.",
            ".llsllsllshhi.",
            ".sssssssssiii.",
            ".wyawya...whi.",
            ".yyayya...hhi.",
            ".aaaaaa...iii.",
            ".wyawyawhiwhi.",
            ".yyayyahhihhi.",
            ".aaaaaaiiiiii.",
            "..............",
        ]
        case .mines: [
            ".wwwwwwwwwwww.",
            "wggggggggggggh",
            "wgggggppkggggh",
            "wggpppppkggggh",
            "wgppppppkggggh",
            "wgggppppkggggh",
            "wgggggppkggggh",
            "wgggggggkggggh",
            "wgggggggkggggh",
            "wgggggkkkkgggh",
            "wggggkkkkkkggh",
            "wggggggggggggh",
            "wggggggggggggh",
            ".hhhhhhhhhhhh.",
        ]
        case .typing: [
            "..............",
            "hh.hhh.hh...w.",
            "hh.hhh.hh...w.",
            "............w.",
            ".oooooooooooo.",
            "oooooooooooood",
            "ossossossossod",
            "oooooooooooood",
            "oossossossoood",
            "oooooooooooood",
            "ossoffffffossd",
            "oooooooooooood",
            ".dddddddddddd.",
            "..............",
        ]
        case .darts: [
            "....pppppp..ii",
            "...pppppppiihi",
            "..ppwwwwwwihi.",
            ".ppwwwppwwhii.",
            "ppwwpppppkwwpp",
            "ppwwppyykpwwpp",
            "ppwppyykyppwpp",
            "ppwppyyyyppwpp",
            "ppwwppyyppwwpp",
            "ppwwppppppwwpp",
            ".ppwwwppwwwpp.",
            "..ppwwwwwwpp..",
            "...pppppppp...",
            "....pppppp....",
        ]
        case .breathe: [
            "........ggg...",
            ".......gghhg..",
            ".......h..gg..",
            "..........gh..",
            "ggggggggggh...",
            "hhhhhhhhhh....",
            "..............",
            ".ggggggggggg..",
            ".hhhhhhhhhhgg.",
            "...........gh.",
            "llllll..h..gh.",
            ".....ll.gggh..",
            ".....ll..hh...",
            "..llll........",
        ]
        }
    }
}
