// Every text the pet shows the person, in Spanish, kept together for the
// planned translation, but a host's own, which is in its folder. What is not copy (bundle ids, defaults keys, symbol
// names, patterns, Claude Code's own words) stays where it is used.

import Foundation

enum Text {
    /// The language the formatters write numbers and dates in.
    static let locale = Locale(identifier: "es")

    // MARK: - Menus and alerts

    static let menuSettings = "Ajustes…"
    static let menuHelp = "Ayuda…"
    static let menuQuit = "Salir"
    static let markSeen = "Ya la he visto"
    static let closeSession = "Cerrar sesión"
    static let cancel = "Cancelar"
    static let reset = "Restablecer"
    static let resetTitle = "¿Restablecer los ajustes?"
    static let resetNote = "Vuelven todos a como venían, animaciones incluidas. La mascota se queda donde está."
    static let closeWorking = "Está trabajando: se perderá el turno en curso."
    static func closeTitle(_ name: String) -> String { "¿Cerrar «\(name)»?" }

    // MARK: - Pet and bubble

    static let tabWaiting = "Esperan"
    static let tabWorking = "Trabajando"
    static let tabInactive = "Inactivas"
    static let emptyWaiting = "Ninguna sesión espera tu respuesta"
    static let emptyWorking = "Ninguna sesión trabajando"
    static let emptyInactive = "Ninguna sesión inactiva"
    static let noWindow = "sin ventana que abrir"
    static let now = "ahora"
    static let apiError = "error de la API"
    static func openIn(_ app: String) -> String { "Abrir en \(app)" }
    static func petLabel(_ tip: String) -> String { "Mascota de Claude: \(tip)" }
    static func sessionsWaiting(_ n: Int) -> String {
        n == 1 ? "1 sesión espera tu respuesta" : "\(n) sesiones esperan tu respuesta"
    }
    static func sessionsNeeding(_ n: Int) -> String { n == 1 ? ", 1 te necesita" : ", \(n) te necesitan" }

    // MARK: - Teams

    static let atWork = "trabajando"
    static let done = "terminado"
    static let waitsForYou = "te espera"
    static let inactive = "en reposo"
    static let unread = "con novedades sin leer"
    static let closed = "cerrado"
    static func agents(_ n: Int) -> String { n == 1 ? "1 agente" : "\(n) agentes" }
    static func supervises(_ n: Int) -> String { "supervisa a \(agents(n))" }
    static func working(_ n: Int) -> String { "\(n) trabajando" }
    static func needing(_ n: Int) -> String { n == 1 ? "1 te necesita" : "\(n) te necesitan" }
    static func waiting(_ n: Int) -> String { n == 1 ? "1 te espera" : "\(n) te esperan" }
    static func agentOf(_ team: String) -> String { "agente de \(team)" }
    static func fold(_ team: String) -> String { "Plegar \(team)" }
    static func unfold(_ team: String) -> String { "Desplegar \(team)" }
    static func lossSupervising(_ n: Int) -> String { "Supervisa a \(agents(n)), que seguirán por su cuenta." }

    // MARK: - Usage limits

    static let limitSession = "Sesión"
    static let limitWeek = "Semana"
    static func limitUsed(_ percent: Int) -> String { "llevas el \(percent) % del límite" }
    static func limitPace(_ pace: Int) -> String { "al \(pace) % del ritmo justo" }
    static func limitRunsOut(_ span: String) -> String { "a este ritmo se agota en \(span)" }
    static func limitResets(_ span: String) -> String { "se reinicia en \(span)" }
    /// How the plate under the pet names the session and the week.
    static let plateSession = "S"
    static let plateWeek = "W"
    /// Its share used, with a thin space, as the plate has little room, and an arrow in place of the sign for a pace to
    /// tell besides its color.
    static func plateShare(_ percent: Int, telling pace: Tier) -> String {
        let sign = switch pace {
        case .low: "%"
        case .mid: "↗"
        case .high: "↑"
        }
        return "\(percent)\u{202f}\(sign)"
    }
    /// 2 d 22 h, 1 h 24 min, 53 min: how long `seconds` are.
    static func span(_ seconds: Int) -> String {
        let days = seconds / 86_400, hours = seconds % 86_400 / 3600, minutes = seconds % 3600 / 60
        return days > 0 ? "\(days) d \(hours) h" : hours > 0 ? "\(hours) h \(minutes) min"
            : minutes > 0 ? "\(minutes) min" : "<1 min"
    }

    // MARK: - Marks, places and reasons

    static let markScheduled = "programada"
    static let markCommand = "comando en marcha"
    static func markAgents(_ n: Int) -> String { n == 1 ? "1 subagente" : "\(n) subagentes" }
    static func markServer(_ ports: [Int]) -> String { "servidor en marcha · \(portList(ports))" }
    static func portList(_ ports: [Int]) -> String {
        (ports.count == 1 ? "puerto " : "puertos ") + ports.map(String.init).joined(separator: ", ")
    }
    static let tipScheduled = "Tiene una tarea programada (un /loop, un recordatorio)"
    static let tipCommand = "Tiene un comando en marcha en segundo plano"
    static func tipAgents(_ label: String) -> String { "Tiene \(label) trabajando en segundo plano" }
    static func tipServer(_ ports: [Int]) -> String { "Dejó un servidor en marcha, en el \(portList(ports))" }
    static func tipFailed(_ failure: String) -> String { "Acabó con un error de la API: \(failure)" }
    static let lossScheduled = "Tiene una tarea programada, que se perderá."
    static let lossCommand = "Tiene un comando en marcha, que se cortará."
    static let lossAgents = "Tiene subagentes trabajando, que se perderán."
    static let lossServer = "Tiene un servidor en marcha, que se cortará."
    static let claudeApp = "la app de Claude"
    static let reasonInput = "espera tu respuesta"
    static let reasonDialog = "tiene un diálogo abierto"
    static let reasonSandbox = "pide acceso de red"
    static let reasonGoal = "propone un objetivo"
    static let reasonNeeded = "te necesita"
    static func reasonApprove(_ what: Substring) -> String { "aprobar \(what)" }

    // MARK: - Ajustes window

    static let settingsTitle = "Ajustes de la mascota"
    static let petSize = "Tamaño de la mascota"
    static let plate = "Límites bajo la mascota"
    static let plateShows = ["Siempre", "Solo en naranja o rojo", "Nunca"]
    static let plateLines = "Líneas"
    static let inactiveAfter = "Considerar inactiva tras"
    static func minutes(_ n: Int) -> String { "\(n) min" }
    static let soundWaiting = "Sonido cuando una sesión pasa a esperarte"
    static let soundNeeded = "Sonido cuando una sesión te necesita"
    static let bubble = "Bocadillo"
    static let bubbleSize = "Tamaño"
    static let bubbleSizes = ["Compacto", "Normal", "Grande"]
    static let headline = "Destacar"
    static let headlines = ["Sesión", "Proyecto"]
    static let bubbleSide = "Posición"
    static let bubbleSides = ["Arriba", "Abajo", "Izquierda", "Derecha"]
    static let closeOnPress = "Cerrarlo al abrir una sesión"
    static let closeOnPressOptions = ["Siempre", "Si es la única que espera", "Nunca"]
    static let bubbleOpens = "Abrirlo"
    static let bubbleOpensOptions = ["Por sí solo", "Solo con un clic"]
    static let limits = "Límites de uso"
    static let limitsSession = "Sesión (5 h)"
    static let limitsWeek = "Semana (7 d)"
    static let limitsModels = "Semana de cada modelo (Fable…)"
    static let paceMidFrom = "Ritmo medio desde"
    static let paceHighAbove = "Ritmo alto por encima de"
    static let paceUnit = "% del ritmo justo"
    static let paceNote = "Ritmo: el % gastado frente al % del tiempo pasado; 100 % agota el límite justo al "
        + "reiniciarse. Naranja desde el medio; rojo, con el rombo relleno, por encima del alto."
    static let limitsFold = "Plegar los límites"
    static let limitsUnfold = "Desplegar los límites"
    static let animations = "Animaciones"
    static let tryOut = "Probar"
    static let moodsNote = "Estados: se repite mientras dura"
    static let eventsNote = "Eventos: se reproduce una vez"
    static let resetSettings = "Restablecer ajustes…"

    // MARK: - Ayuda window

    static let helpTitle = "Ayuda de la mascota"
    static let helpTabs = "Pestañas del bocadillo"
    static let helpMarks = "Delante de lo destacado de la sesión"
    static let helpPlaces = "Al final de la fila: dónde te lleva pulsarla"
    static let helpPet = "En la mascota"
    static let helpAlerts = "Avisos"
    static let helpMouse = "Ratón"
    static let helpSound = "Sonido"
    static let helpClick = "Clic"
    static let helpDoubleClick = "Doble clic"
    static let helpDrag = "Arrastrar"
    static let helpRightClick = "Clic derecho"

    static let tabWaitingHelp = "Las que acabaron su turno hace menos de lo que marca «Considerar inactiva tras» "
        + "en Ajustes, y las bloqueadas, por mucho que haga."
    static let tabWorkingHelp = "Las que están en un turno, y las que siguen solas: "
        + "con una tarea programada, un comando o subagentes en segundo plano."
    static let tabInactiveHelp = "Las que llevan más de ese tiempo sin moverse, "
        + "y las que marcaste con «Ya la he visto»."
    static let markBlockedHelp = "Se ha parado en algo que solo tú puedes contestar: "
        + "un permiso, una pregunta o un plan. Espera aunque haga rato."
    static let markScheduledHelp = "Tiene una tarea programada (un /loop, un recordatorio): "
        + "sigue sola, así que está en «Trabajando»."
    static let markCommandHelp = "Dejó un comando corriendo en segundo plano (un build, los hooks de un commit): "
        + "sigue en «Trabajando» hasta que acabe. Un servidor no cuenta."
    static let markAgentsHelp = "Tiene subagentes trabajando en segundo plano: sigue en «Trabajando» hasta que acaben."
    static let markServerHelp = "Dejó un servidor en marcha (un comando que escucha en un puerto, como `pnpm dev`): "
        + "no acaba solo, así que la sesión espera por ti como cualquier otra."
    static let markFailedHelp = "Su último turno acabó con un error de la API (un límite, la conexión perdida); "
        + "se quita al volver a escribirle."
    static let placeDesktopHelp = "Te lleva a la sesión en la app de Claude."
    static let placeAppHelp = "Trae al frente la app donde corre, como su terminal; no sabe llegar a la pestaña."
    static let placeNowhereHelp = "Sin icono: no hay ventana a la que llevarte."
    static let badgeHelp = "Cuántas sesiones esperan tu respuesta."
    static let badgeBlockedHelp = "Igual, en rojo cuando alguna te necesita para seguir."
    static let plateHelp = "Con el bocadillo cerrado, lo que llevas gastado de la sesión (S) y de la semana (W), con "
        + "el color de su ritmo. La muesca de cada línea marca cuánto ha pasado de su ventana: si la línea la "
        + "adelanta, gastas más rápido de lo que pasa el tiempo. Con el puntero encima lo dice en palabras. En "
        + "Ajustes eliges cuándo se ve, cuál de los dos y si lleva las líneas. Si macOS tiene puesto «Diferenciar "
        + "sin color», una flecha en vez del % acompaña al color: ↗ con el naranja y ↑ con el rojo."
    static let soundHelp = "Uno cuando una sesión pasa a esperarte y otro cuando te necesita; "
        + "cada uno se apaga en Ajustes."
    /// `hosts` are the apps that tell the pet which session the person has in front of them.
    static func bubbleHelp(hosts: [String]) -> String {
        let unless = hosts.isEmpty ? "" : ", salvo que ya la tengas delante en \(hosts.joined(separator: " o "))"
        return "Se abre solo cuando una sesión acaba o te necesita\(unless). Se cierra solo cuando ya no espera "
            + "ninguna, salvo que lo abrieras tú sin que esperara ninguna. Con «Abrirlo» en Ajustes puedes dejar que "
            + "solo lo abra y lo cierre tu clic."
    }
    static let limitsHelp = "Al pie del bocadillo, en cualquier pestaña, lo que llevas gastado de cada límite de uso, "
        + "como lo cuenta bar-limits. El rombo marca cuánto ha pasado de su ventana: si la barra lo adelanta, gastas "
        + "más rápido de lo que pasa el tiempo. Cada uno toma el color de su ritmo, lo gastado frente al tiempo "
        + "pasado: sin color por debajo del 95 % del ritmo justo, naranja hasta el 105 % y rojo por encima, con el "
        + "rombo relleno; sin color también al empezar su ventana, cuando aún es pronto para juzgarlo. Esos dos "
        + "umbrales se cambian en Ajustes, aparte de los de bar-limits. Con el puntero encima dice cuándo se agotaría "
        + "a ese ritmo. Un clic en su título los pliega a una línea con lo que llevas de cada uno, y otro los "
        + "despliega. Cada barra se oculta en Ajustes."
    static let clickHelp = "En la mascota, abre o cierra el bocadillo. En una sesión, te lleva a ella; "
        + "el bocadillo se cierra o no según «Cerrarlo al abrir una sesión» en Ajustes."
    static let doubleClickHelp = "En una sesión, te lleva a ella y además cierra el bocadillo."
    static let dragHelp = "Mueve la mascota; el bocadillo la sigue."
    static let rightClickHelp = "En la mascota: Ajustes, Ayuda y Salir. "
        + "En una sesión: «Ya la he visto» (si espera sin estar bloqueada) y «Cerrar sesión»."
}
