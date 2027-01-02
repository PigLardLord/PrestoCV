import Foundation
import Testing

// MARK: - Language Variety Tests

/// The new app speaks two varieties of Spanish and two of Portuguese (#590): `es` is the Spanish of Latin America and
/// `pt` the Portuguese of Brazil, as in the 1.0 app (`docs/release/store-listing.md`; migration step 5-15b, #408);
/// `es-ES` is the Spanish of Spain and `pt-PT` the Portuguese of Portugal. A catalog that mixes two varieties speaks
/// none at all.
///
/// How each variety addresses the person:
/// - `pt`: "você" ("seu currículo", "Salve");
/// - `pt-PT`: the third person with no pronoun ("o seu CV", "Crie", "Escreva"), as its store listing does: never "tu",
///   never "você";
/// - `es` and `es-ES`: "tú" ("tu CV", "Escribe").
///
/// Each marker is a word that the app's texts in their variety have no use for in any meaning: a word only the other
/// variety uses, one the variety uses only in a meaning the app has no need of (Portugal's "salvar" is to rescue), or
/// a form of address that is not the app's. It is matched as a whole word, in any case, so "tu" does not match
/// "tutorial".
///
/// A word that the variety uses in a meaning the app may need is no marker, even where the app chose another word:
/// Brazil keeps things with "guardar" and removes them with "eliminar", while the app saves with "salvar" and
/// deletes with "excluir"; Latin America also says "añadir" and "versión móvil"; Portugal also says "digitar", and
/// Spain "escanear". Those choices are in the texts, and a person reads them; this check would reject a correct text.
@Suite("Language Variety Tests")
struct LanguageVarietyTests {

    private static let catalogFiles = [CatalogUnderCheck.next.catalog, "PrestoCVNext/Resources/InfoPlist.xcstrings"]
    private static let planted = "Tools/SourceChecks/Tests/SourceChecksTests/Localization/Planted/Varieties.xcstrings"

    /// The languages of the catalog that are a variety of a language the app speaks in two.
    private static let varieties = ["es", "es-ES", "pt", "pt-PT"]

    /// The markers of the other variety, by language of the catalog.
    static let markersOfTheOtherVariety: [String: [String]] = [
        "es": [
            // The vosotros forms of Spain: Latin America says "ustedes" ("pueden", "tienen", "su").
            "vosotros", "vosotras", "podéis", "tenéis", "vuestro", "vuestra", "vuestros", "vuestras",
            // Spain's word for a computer: Latin America says "computadora".
            "ordenador", "ordenadores",
            // The store is feminine in Spain: the app's Latin American texts say "el App Store".
            "la App Store",
        ],
        "es-ES": [
            // The usted forms, singular and plural: the app says "tú", and Spain keeps "ustedes" for formal address.
            "usted", "ustedes",
            // Latin America's words for a computer, a mobile phone and a CV: Spain says "ordenador", "móvil" and
            // "currículum".
            "computadora", "computadoras", "computación", "celular", "celulares", "hoja de vida",
            // Latin America's "add": Spain says "añadir".
            "agregar", "agrega", "agrégalo", "agrégala", "agregado", "agregada", "agregó",
            // The system's settings are "Configuración" in Latin America: Spain's iPhone says "Ajustes".
            "en Configuración", "abrir Configuración", "abre Configuración",
            // The store is masculine in the Latin American texts: Spain says "la App Store".
            "el App Store", "del App Store", "al App Store",
            // What just happened, in the simple past of Latin America: Spain says "no se ha podido".
            "no se pudo", "no se pudieron",
            // Latin America's words of the trades: Spain says "camarero", "fontanero" and "carné de conducir".
            "mesero", "mesera", "meseros", "meseras", "plomero", "plomera", "licencia de conducir",
        ],
        "pt": [
            // Portugal's words for a file, a screen, a user, a record and a mobile phone: Brazil says "arquivo", "tela",
            // "usuário", "registro" and "celular".
            "ficheiro", "ficheiros", "ecrã", "ecrãs", "utilizador", "utilizadores", "registo", "registos", "telemóvel",
            "telemóveis",
            // Portugal's spelling of a section: Brazil writes "seção".
            "secção", "secções",
            // Portugal's "share", password and spelling of a contact: Brazil says "compartilhar", "senha", "contato".
            "partilhar", "partilhe", "partilhado", "palavra-passe", "contacto", "contactos", "contactar",
            // The tu forms, Portugal's way to address the person: the app, as 1.0, says "você" ("seu", "sua").
            "tu", "teu", "tua", "teus", "tuas",
            // The verbs' tu forms, which address the person as "tu" as the pronouns do, in a text with no pronoun:
            // in the present ("podes"), the present subjunctive ("não envies"), the future subjunctive and the
            // personal infinitive ("se precisares", "antes de o enviares") and the past ("o que fizeste"). The app
            // says "você pode", "não envie", "se precisar", "antes de enviá-lo" and "o que você fez". A tu form that
            // is also another word is no marker: the imperatives "confirma" and "troca" are also "ele confirma" and
            // "ele troca", "precisas" is also "datas precisas", "escolhas" also "as escolhas", "deste" also
            // "deste currículo" and "tens", as the case is not matched, also "TENS", the electrotherapy of a
            // physiotherapist's CV. "estás" and "dás" are matched with their accent, so "estas datas" and "das" are
            // no match.
            "podes", "queres", "sabes", "estás", "vais", "deves", "consegues", "preferes", "gostas", "escolhes",
            "dizes", "fazes", "ficas", "dás", "vês", "és", "envias", "adicionas", "abres", "usas", "escreves",
            "possas", "tenhas", "queiras", "sejas", "faças", "precises", "envies", "esqueças", "digas",
            "precisares", "enviares", "escolheres", "quiseres", "puderes", "tiveres", "fizeres", "fores", "estiveres",
            "usares", "preferires", "adicionares", "guardares", "criares",
            "foste", "fizeste", "escolheste", "enviaste", "guardaste",
        ],
        "pt-PT": [
            // The forms of address: the app says neither "você" nor "tu" to a person in Portugal.
            "você", "vocês", "tu", "teu", "tua", "teus", "tuas",
            // Brazil's words for a file, a screen, a user, a record, a mobile phone and a password: Portugal says
            // "ficheiro", "ecrã", "utilizador", "registo", "telemóvel" and "palavra-passe".
            "arquivo", "arquivos", "tela", "telas", "usuário", "usuários", "registro", "registros", "celular",
            "celulares", "senha", "senhas",
            // Brazil's spelling of a section, a camera, a contact and "electronic": Portugal writes "secção", "câmara",
            // "contacto" and "eletrónico".
            "seção", "seções", "câmera", "câmeras", "contato", "contatos", "contatar", "eletrônico", "eletrônica",
            // Brazil's save, delete, share and download: Portugal says "guardar", "eliminar", "partilhar" and
            // "descarregar". What an import leaves out is "deixado de fora", not "excluído".
            "salvar", "salve", "salvo", "salva", "salvos", "salvas", "excluir", "exclua", "excluído", "excluída",
            "excluídos", "excluídas", "compartilhar", "compartilhe", "compartilhado", "baixar", "baixe",
            // Brazil's progressive, which the app's statuses are written in: Portugal says "A ler…", "A guardar…".
            "carregando", "lendo", "abrindo", "salvando", "preparando", "verificando", "removendo", "conectando",
            "comprando",
            // An app is masculine in Brazil, and "aplicativo" is only Brazilian: Portugal says "a app".
            "o app", "do app", "no app", "ao app", "este app", "deste app", "neste app", "aplicativo", "aplicativos",
            // The system's settings are "Ajustes" on Brazil's iPhone: Portugal's says "Definições".
            "Ajustes",
            // Brazil's "intermediate", which is a middleman in Portugal: a language level is "intermédio".
            "intermediário",
            // Brazil's words of work: Portugal says "equipa", "gerir", "formação", "camião" and "carta de condução".
            "equipe", "equipes", "gerenciar", "treinamento", "treinamentos", "caminhão", "caminhões",
            "carteira de motorista",
        ],
    ]

    /// The markers that a text of one key keeps, by language and key, each with its reason.
    private static let kept: [String: [String: Set<String>]] = [
        "pt-PT": [
            // LinkedIn has one Portuguese, Brazil's: the guide names its menus and its button as the person reads them.
            "import.linkedin.step1": ["baixar"],
            "import.linkedin.step2": ["arquivo"],
        ],
    ]

    /// The markers of the other variety in a text, in the order of the list.
    static func markers(in text: String, language: String) -> [String] {
        (markersOfTheOtherVariety[language] ?? []).filter { marker in
            text.range(
                of: "\\b\(NSRegularExpression.escapedPattern(for: marker))\\b",
                options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    /// The markers of each key's texts in `language`, by key, of the catalog at `path`.
    private static func markers(of path: String, in language: String) throws -> [String: [String]] {
        let catalog = try LocalizationCatalog(contentsOf: Repository.root.appendingPathComponent(path))
        var found: [String: [String]] = [:]
        for key in catalog.keys {
            let texts = catalog.texts(of: key, in: language) ?? []
            let markers = texts.flatMap { Self.markers(in: $0, language: language) }
            if !markers.isEmpty { found[key] = markers }
        }
        return found
    }

    @Test("Each variety of Spanish and Portuguese is written without the words of the other", arguments: varieties)
    func textsAreOfTheirVariety(_ language: String) throws {
        for file in Self.catalogFiles {
            let catalog = try LocalizationCatalog(contentsOf: Repository.root.appendingPathComponent(file))
            let written = catalog.keys.filter { catalog.texts(of: $0, in: language) != nil }
            let found = try Self.markers(of: file, in: language).compactMap { key, markers -> String? in
                let wrong = markers.filter { !(Self.kept[language]?[key]?.contains($0) ?? false) }
                return wrong.isEmpty ? nil : "\(key): \(wrong)"
            }.sorted()

            #expect(!written.isEmpty, "\(file) has no text in \(language)")
            #expect(found.isEmpty, "\(file) in \(language) uses words of the other variety: \(found)")
        }
    }

    @Test("A word of the other variety is found in each of the four, in a plural too; a right word is not", arguments: [
        ("es", ["plant.wrong": ["ordenador"]]),
        ("es-ES", ["plant.wrong": ["computadora"]]),
        ("pt", ["plant.wrong": ["ficheiro"]]),
        ("pt-PT", ["plant.wrong": ["arquivo"], "plant.wrong_plural": ["arquivos"]]),
    ])
    func plantedWordsAreFound(language: String, found: [String: [String]]) throws {
        #expect(try Self.markers(of: Self.planted, in: language) == found)
    }

    @Test("A text that keeps a word of the other variety still has it")
    func keptWordsAreStillNeeded() throws {
        for (language, keys) in Self.kept {
            let found = try Self.markers(of: CatalogUnderCheck.next.catalog, in: language)
            for (key, words) in keys {
                let said = Set(found[key] ?? [])
                #expect(words.isSubset(of: said), "\(key) (\(language)) no longer says \(words): remove it")
            }
        }
    }

    @Test("A marker is found as a whole word in any case, and correct text of the app's variety has none", arguments: [
        ("Não foi possível ler o Ficheiro.", "pt", ["ficheiro"]),
        ("Toca no ecrã para abrir os teus registos.", "pt", ["ecrã", "registos", "teus"]),
        ("Confirma cada campo antes de o enviares. Podes copiá-lo, se quiseres.", "pt",
         ["podes", "enviares", "quiseres"]),
        ("Se tens dúvidas, adiciona o que precisares com o nível que escolheres.", "pt",
         ["precisares", "escolheres"]),
        ("Não te esqueças do que fizeste nem envies o CV se não estás pronto.", "pt",
         ["estás", "envies", "esqueças", "fizeste"]),
        ("Queres saber se consegues? Sabes o que preferes, vais ver que deves tentar.", "pt",
         ["queres", "sabes", "vais", "deves", "consegues", "preferes"]),
        ("Gostas do que escolhes? Dizes o que fazes, ficas com o que dás e vês que és capaz.", "pt",
         ["gostas", "escolhes", "dizes", "fazes", "ficas", "dás", "vês", "és"]),
        ("Abres o documento, usas o modelo, escreves o resumo, adicionas a foto e envias o CV.", "pt",
         ["envias", "adicionas", "abres", "usas", "escreves"]),
        ("Embora não possas nem tenhas tempo, não queiras desistir nem sejas tímido.", "pt",
         ["possas", "tenhas", "queiras", "sejas"]),
        ("Talvez precises de ajuda: faças o que faças, não digas que não.", "pt", ["faças", "precises", "digas"]),
        ("Quando puderes e tiveres tempo, faz o CV; quando o fizeres e fores à entrevista, sorri.", "pt",
         ["puderes", "tiveres", "fizeres", "fores"]),
        ("Se estiveres calmo e usares o modelo que preferires, corre bem.", "pt",
         ["estiveres", "usares", "preferires"]),
        ("Antes de adicionares a foto, guardares o CV e criares outro, vê o que já foste.", "pt",
         ["adicionares", "guardares", "criares", "foste"]),
        ("Revê o que escolheste, o que enviaste e o que guardaste.", "pt", ["escolheste", "enviaste", "guardaste"]),
        ("Podéis abrirlo desde vuestro ordenador.", "es", ["podéis", "vuestro", "ordenador"]),
        ("Confira cada campo antes de enviá-lo. Você pode copiá-lo, se quiser.", "pt", []),
        ("Se tiver dúvidas, adicione o que precisar com o nível que escolher.", "pt", []),
        ("O app confirma cada campo e troca o cargo pelo empregador.", "pt", []),
        ("Datas precisas e boas escolhas: estas linhas são deste currículo.", "pt", []),
        ("Ele vê o que você dá e escolhe o que é seu.", "pt", []),
        ("Experiência em reabilitação das mãos com TENS e ultrassom.", "pt", []),
        ("Carregando seus currículos…", "pt", []),
        ("Para carregar o arquivo, toque em Arquivos na tela.", "pt", []),
        ("Excluir “%@”? O currículo salvo será excluído.", "pt", []),
        ("Um tutorial de registro do usuário", "pt", []),
        ("Para guardar o celular, escolha uma gaveta.", "pt", []),
        ("Eliminar as linhas duplicadas do currículo", "pt", []),
        ("Por intermédio da escola, você fez o curso.", "pt", []),
        ("Você pode mudar o nome do arquivo.", "pt", []),
        ("O app começou a carregar o arquivo.", "pt", []),
        ("Agregar idioma", "es", []),
        ("No se pudo abrir el CV. Guárdalo en el celular.", "es", []),
        ("Puedes añadir otro CV.", "es", []),
        ("Abre la versión móvil del sitio.", "es", []),
        ("El botón pulsado se ve más oscuro.", "es", []),
        ("Ella ha podido volver al trabajo.", "es", []),
        ("Guardar como copia", "es", []),
        ("El precio abre la App Store.", "es", ["la App Store"]),
        ("Partilhe o CV com um contacto.", "pt", ["partilhe", "contacto"]),
        ("Agrega tu celular en la computadora.", "es-ES", ["computadora", "celular", "agrega"]),
        ("Permite la cámara en Configuración. No se pudo abrir el App Store.", "es-ES",
         ["en Configuración", "el App Store", "no se pudo"]),
        ("Revise usted su hoja de vida.", "es-ES", ["usted", "hoja de vida"]),
        ("Añade tu móvil. No se ha podido abrir la App Store en tu ordenador.", "es-ES", []),
        ("Escanea tu CV, listo para enviar, con una configuración sencilla.", "es-ES", []),
        ("Você salvou? Salve o arquivo e compartilhe na tela.", "pt-PT",
         ["você", "arquivo", "tela", "salve", "compartilhe"]),
        ("Lendo seu CV… Permita que o app use a câmera em Ajustes.", "pt-PT", ["câmera", "lendo", "o app", "Ajustes"]),
        ("Guarda o teu CV: B1 – Intermediário", "pt-PT", ["teu", "intermediário"]),
        ("A ler o seu CV… Permita que a app use a câmara nas Definições.", "pt-PT", []),
        ("Escreva o endereço, começando por https://, e guarde o ficheiro no ecrã.", "pt-PT", []),
        ("Pode digitar o contacto da equipa, B1 – Intermédio, e partilhar a app.", "pt-PT", []),
    ])
    func markersAreWholeWords(text: String, language: String, markers: [String]) {
        #expect(Self.markers(in: text, language: language) == markers)
    }
}
