//  BudgetAssetGallery.swift
//  expense

import SwiftUI

enum BudgetAssets {
    static let cats = ["cat_smug", "cat_sleepy", "cat_bored", "cat_suspicious", "cat_sassy", "cat_shocked", "cat_cursed", "cat_dead", "cat_thinking"]
    static let accessories = ["acc_talk", "acc_bowtie", "acc_bandage", "acc_monocle", "acc_shades", "acc_nightcap", "acc_tophat", "acc_hardhat", "acc_halo", "acc_zzz"]
    static let fx = ["flame", "flame_tall", "ember", "smoke_puff", "smoke_puff_dark", "ecg_monitor", "iv_drip", "bubble"]
}

#Preview("Asset gallery") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
            ForEach(BudgetAssets.cats + BudgetAssets.accessories + BudgetAssets.fx, id: \.self) { name in
                VStack(spacing: 2) {
                    Image(name).resizable().scaledToFit().frame(height: 90)
                    Text(name).font(.caption2)
                }
                .padding(4)
                .background(Color.gray.opacity(0.15), in: .rect(cornerRadius: Radius.xs))
            }
        }
        .padding()
    }
}
