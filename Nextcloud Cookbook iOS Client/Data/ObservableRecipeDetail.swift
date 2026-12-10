//
//  ObservableRecipeDetail.swift
//  Nextcloud Cookbook iOS Client
//
//  Created by Vincent Meilinger on 01.03.24.
//

import Foundation
import SwiftUI

class ObservableRecipeDetail: ObservableObject {
    // Cookbook recipe detail fields
    var id: Int?
    var externalSourceId: String?
    @Published var name: String
    @Published var keywords: [String]
    @Published var image: String
    @Published var imageUrl: String
    @Published var prepTime: DurationComponents
    @Published var cookTime: DurationComponents
    @Published var totalTime: DurationComponents
    @Published var description: String
    @Published var url: String
    @Published var recipeYield: Int
    @Published var recipeCategory: String
    @Published var tool: [String]
    @Published var recipeIngredient: [String]
    @Published var recipeInstructions: [String]
    @Published var nutrition: [String:String]
    
    // Additional functionality
    @Published var ingredientMultiplier: Double
    
    
    
    init() {
        id = nil
        externalSourceId = nil
        name = String(localized: "New Recipe")
        keywords = []
        image = ""
        imageUrl = ""
        prepTime = DurationComponents()
        cookTime = DurationComponents()
        totalTime = DurationComponents()
        description = ""
        url = ""
        recipeYield = 1
        recipeCategory = ""
        tool = []
        recipeIngredient = []
        recipeInstructions = []
        nutrition = [:]
        
        ingredientMultiplier = 1
    }
    
    init(_ recipeDetail: RecipeDetail) {
        id = recipeDetail.id
        externalSourceId = recipeDetail.externalSourceId
        name = recipeDetail.name
        keywords = recipeDetail.keywords.isEmpty ? [] : recipeDetail.keywords.components(separatedBy: ",")
        image = recipeDetail.image ?? ""
        imageUrl = recipeDetail.imageUrl ?? ""
        prepTime = DurationComponents.fromPTString(recipeDetail.prepTime ?? "")
        cookTime = DurationComponents.fromPTString(recipeDetail.cookTime ?? "")
        totalTime = DurationComponents.fromPTString(recipeDetail.totalTime ?? "")
        description = recipeDetail.description
        url = recipeDetail.url ?? ""
        recipeYield = recipeDetail.recipeYield == 0 ? 1 : recipeDetail.recipeYield // Recipe yield should not be zero
        recipeCategory = recipeDetail.recipeCategory
        tool = recipeDetail.tool
        recipeIngredient = recipeDetail.recipeIngredient
        recipeInstructions = recipeDetail.recipeInstructions
        nutrition = recipeDetail.nutrition
        
        ingredientMultiplier = Double(recipeDetail.recipeYield == 0 ? 1 : recipeDetail.recipeYield)
    }
    
    /// Key of this recipe's section in the grocery list.
    var groceryListKey: String { id.map(String.init) ?? "" }

    func toRecipeDetail() -> RecipeDetail {
        return RecipeDetail(
            name: self.name,
            keywords: self.keywords.joined(separator: ","),
            dateCreated: "",
            dateModified: "",
            image: self.image,
            imageUrl: self.imageUrl,
            id: self.id,
            externalSourceId: self.externalSourceId,
            prepTime: self.prepTime.toPTString(),
            cookTime: self.cookTime.toPTString(),
            totalTime: self.totalTime.toPTString(),
            description: self.description,
            url: self.url,
            recipeYield: self.recipeYield,
            recipeCategory: self.recipeCategory,
            tool: self.tool,
            recipeIngredient: self.recipeIngredient,
            recipeInstructions: self.recipeInstructions,
            nutrition: self.nutrition
        )
    }
    
    static func applyMarkdownStyling(_ text: String) -> AttributedString {
        if var markdownString = try? AttributedString(
            markdown: text,
            options: .init(
                        allowsExtendedAttributes: true,
                        interpretedSyntax: .full,
                        failurePolicy: .returnPartiallyParsedIfPossible
                     )
        ) {
            for (intentBlock, intentRange) in markdownString.runs[AttributeScopes.FoundationAttributes.PresentationIntentAttribute.self].reversed() {
                    guard let intentBlock = intentBlock else { continue }
                    for intent in intentBlock.components {
                        switch intent.kind {
                        case .header(level: let level):
                            switch level {
                            case 1:
                                markdownString[intentRange].font = .system(.title).bold()
                            case 2:
                                markdownString[intentRange].font = .system(.title2).bold()
                            case 3:
                                markdownString[intentRange].font = .system(.title3).bold()
                            default:
                                break
                            }
                        default:
                            break
                        }
                    }
                    
                    if intentRange.lowerBound != markdownString.startIndex {
                        markdownString.characters.insert(contentsOf: "\n", at: intentRange.lowerBound)
                    }
                }
            return markdownString
        }
        return AttributedString(text)
    }
    
    static func adjustIngredient(_ ingredient: AttributedString, by factor: Double) -> AttributedString {
        if factor == 0 {
            return ingredient
        }
        // Match mixed fractions first
        var matches = ObservableRecipeDetail.matchPatternAndMultiply(
            .mixedFraction,
            in: String(ingredient.characters),
            multFactor: factor
        )
        // Then match fractions, exclude mixed fraction ranges
        matches.append(contentsOf:
            ObservableRecipeDetail.matchPatternAndMultiply(
                .fraction,
                in: String(ingredient.characters),
                multFactor: factor,
                excludedRanges: matches.map({ tuple in tuple.1 })
            )
        )
        // Match numbers at last, exclude all prior matches
        matches.append(contentsOf:
            ObservableRecipeDetail.matchPatternAndMultiply(
                .number,
                in: String(ingredient.characters),
                multFactor: factor,
                excludedRanges: matches.map({ tuple in tuple.1 })
            )
        )
        // Sort matches by match range lower bound, descending.
        matches.sort(by: { a, b in a.1.lowerBound > b.1.lowerBound})

        var attributedString = ingredient
        
        for (newSubstring, matchRange) in matches {
            guard let range = Range(matchRange, in: attributedString) else { continue }
            var attributedSubString = AttributedString(newSubstring)
            //attributedSubString.foregroundColor = .ncTextHighlight
            attributedSubString.font = .system(.body, weight: .bold)
            attributedString.replaceSubrange(range, with: attributedSubString)
        }
        
        return attributedString
    }
    
    static func matchPatternAndMultiply(_ expr: RegexPattern, in str: String, multFactor: Double, excludedRanges: [Range<String.Index>]? = nil) -> [(String, Range<String.Index>)] {
        var foundMatches: [(String, Range<String.Index>)] = []
        do {
            let regex = try NSRegularExpression(pattern: expr.pattern)
            let matches = regex.matches(in: str, range: NSRange(str.startIndex..., in: str))
            
            for match in matches {
                guard let matchRange = Range(match.range, in: str) else { continue }
                if let excludedRanges = excludedRanges,
                   excludedRanges.contains(where: { $0.overlaps(matchRange) }) {
                    // If there's an overlap, skip this match.
                    continue
                }
                
                let matchedString = String(str[matchRange])
                
                // Process each match based on its type
                var adjustedValue: Double = 0
                switch expr {
                case .number:
                    guard let number = numberFormatter.number(from: matchedString) else { continue }
                    adjustedValue = number.doubleValue
                case .fraction:
                    let fracComponents = matchedString.split(separator: "/")
                    guard fracComponents.count == 2 else { continue }
                    guard let nominator = Double(fracComponents[0]) else { continue }
                    guard let denominator = Double(fracComponents[1]), denominator > 0 else { continue }
                    adjustedValue = nominator/denominator
                case .mixedFraction:
                    guard match.numberOfRanges == 4 else { continue }
                    guard let intRange = Range(match.range(at: 1), in: str) else { continue }
                    guard let nomRange = Range(match.range(at: 2), in: str) else { continue }
                    guard let denomRange = Range(match.range(at: 3), in: str) else { continue }
                    guard let number = Double(str[intRange]),
                            let nominator = Double(str[nomRange]),
                            let denominator = Double(str[denomRange]), denominator > 0
                    else { continue }
                    adjustedValue = number + nominator/denominator
                }
                let formattedAdjustedValue = formatNumber(adjustedValue * multFactor)
                foundMatches.append((formattedAdjustedValue, matchRange))
            }
            return foundMatches
        } catch {
            print("Regex error: \(error.localizedDescription)")
        }
        return []
    }
    
    static func formatNumber(_ value: Double) -> String {
        if value <= 0.0001 {
            return "0"
        }
        var integerPart = Int(value)
        let decimalPart = value - Double(integerPart)

        if decimalPart < 0.0001 {
            return String(integerPart)
        }

        // An exact sixth or sixteenth stays as it is. Anything else goes to the
        // nearest half, third, quarter or eighth, the fractions found on measuring
        // cups and spoons. On a tie the smaller denominator wins.
        var numerator = 0
        var denominator = 1
        if let exact = [6, 16].first(where: { candidate in
            let scaled = decimalPart * Double(candidate)
            return abs(scaled - scaled.rounded()) < 1e-6
        }) {
            denominator = exact
            numerator = Int((decimalPart * Double(exact)).rounded())
        } else {
            var smallestError = Double.infinity
            for candidate in [2, 3, 4, 8] {
                let candidateNumerator = Int((decimalPart * Double(candidate)).rounded())
                let error = abs(decimalPart - Double(candidateNumerator) / Double(candidate))
                if error < smallestError - 1e-9 {
                    smallestError = error
                    numerator = candidateNumerator
                    denominator = candidate
                }
            }
        }

        if numerator == denominator {
            integerPart += 1
            numerator = 0
        }
        if numerator == 0 {
            // Too small for a kitchen fraction, so show the number as it is.
            return integerPart > 0 ? String(integerPart) : (numberFormatter.string(from: NSNumber(value: value)) ?? "0")
        }

        let divisor = greatestCommonDivisor(numerator, denominator)
        let fraction = "\(numerator / divisor)/\(denominator / divisor)"
        return integerPart > 0 ? "\(integerPart) \(fraction)" : fraction
    }

    private static func greatestCommonDivisor(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : greatestCommonDivisor(b, a % b)
    }
    
    func ingredientUnitsToMetric() {
        // TODO: Convert imperial units in recipes to metric units
    }
}

enum RegexPattern: String, CaseIterable, Identifiable {
    case mixedFraction, fraction, number
    
    var id: String { self.rawValue }
    
    var pattern: String {
        switch self {
        case .mixedFraction:
            #"(\d+)\s+(\d+)/(\d+)"#
        case .fraction:
            #"(?:[1-9][0-9]*|0)\/([1-9][0-9]*)"#
        case .number:
            #"(\d+([.,]\d+)?)"#
        }
    }
    
    var localizedDescription: LocalizedStringKey {
        switch self {
        case .mixedFraction:
            "Mixed fraction"
        case .fraction:
            "Fraction"
        case .number:
            "Number"
        }
    }
}

