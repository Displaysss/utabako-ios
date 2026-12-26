import SwiftUI
import WidgetKit

@main
struct UtabakoActivityBundle: WidgetBundle {
    var body: some Widget {
        NowWidget()
        LyricsWidget()
        BigCoverWidget()
        QueueWidget()
        MixesWidget()
        LockSongWidget()
        LockPlayWidget()
        LockLyricWidget()
    }
}
