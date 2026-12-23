//
//  GameViewController.swift
//  Darkened Path
//
//  Created by Derry Meiraldy on 12/22/26.
//

import SpriteKit
import UIKit

final class GameViewController: UIViewController {
    private var hasPresented = false

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Present once real bounds and safe-area insets are known, so the
        // portrait layout can size the arena around the notch and home bar.
        guard !hasPresented, let skView = view as? SKView, skView.bounds.width > 0 else { return }
        hasPresented = true

        // Sibling order is respected: composite shape nodes rely on child order
        // for layering, which keeps the placeholder art free of zPosition bookkeeping.
        skView.ignoresSiblingOrder = false
        skView.isMultipleTouchEnabled = true
        #if DEBUG
        skView.showsFPS = true
        skView.showsNodeCount = true
        #endif
        FontRegistry.registerBundledFonts()
        AudioManager.shared.start()
        skView.presentScene(MenuScene(size: skView.bounds.size))
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        .portrait
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }
}
