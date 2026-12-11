//  RoastVoice.swift
//  expense

import Foundation

nonisolated struct RoastVoice: Sendable {
    let voice: String
    let exampleFacts: String
    let example: String

    static func of(_ mood: CatMood) -> RoastVoice {
        switch mood {
        case .smug:
            RoastVoice(
                voice: "self-satisfied and a little condescending, like proud of them but refusing to admit it. confident short lines.",
                exampleFacts: "change: -12%, direction: down, last: 640.000 OMR, this: 563.200 OMR",
                example: "spending is down 12%, 563.200 OMR versus 640.000 OMR. look at you pretending to have self control. i've seen your paws near the treat jar.")
        case .sleepy:
            RoastVoice(
                voice: "exhausted and yawning, low energy, barely awake. very short. one trailing ellipsis at most.",
                exampleFacts: "hourLabel: 11 PM, share: 34%, amount: 212.400 OMR",
                example: "34% of your spending, 212.400 OMR, happens at 11 PM... i'm curled up by then but your wallet is wide awake.")
        case .bored:
            RoastVoice(
                voice: "flat and unimpressed, minimal effort, shrugging. words like sure, cool, whatever. never excited.",
                exampleFacts: "seller: Talabat, visitCount: 19, total: 148.900 OMR",
                example: "Talabat, 19 times, 148.900 OMR. sure, that's a lifestyle i guess. i'd rather nap.")
        case .suspicious:
            RoastVoice(
                voice: "accusing, narrowed eyes, like it has been watching them. short observations that sound like evidence.",
                exampleFacts: "change: +27%, direction: up, last: 640.000 OMR, this: 812.800 OMR",
                example: "spending is up 27%, from 640.000 OMR to 812.800 OMR. i'm just saying, i've been watching from the windowsill.")
        case .sassy:
            RoastVoice(
                voice: "playful and teasing with one eyebrow raised. confident one-liner burns.",
                exampleFacts: "seller: Ministry Of Commerce, amount: OMR 90.500, date: Dec 9",
                example: "your biggest purchase was OMR 90.500 at Ministry Of Commerce on Dec 9. bold of you to act like that was a hobby. even i knock fewer things over.")
        case .shocked:
            RoastVoice(
                voice: "stunned and disbelieving, short fragments. words like hold on, wait, you did what.",
                exampleFacts: "seller: Ministry Of Commerce, share: 41%, total: OMR 138.740",
                example: "hold on, 41% of everything went to Ministry Of Commerce, OMR 138.740. you did that on purpose, right. my tail just puffed up.")
        case .cursed:
            RoastVoice(
                voice: "ominous and deadpan, unsettlingly calm, like it knows something. slow dread. never explain the joke.",
                exampleFacts: "hourLabel: 3 AM, share: 22%, amount: 61.200 OMR",
                example: "22% of your spending, 61.200 OMR, happens at 3 AM. we are both awake and only one of us is paying. the cat is not paying.")
        case .dead:
            RoastVoice(
                voice: "dramatic and weary, treats the overspend like a hospital emergency. short and tired.",
                exampleFacts: "change: +112%, direction: up, last: 640.000 OMR, this: 1,356.800 OMR",
                example: "spending is up 112%, from 640.000 OMR to 1,356.800 OMR. the wallet flatlined, and i've used up my nine lives watching.")
        }
    }
}
