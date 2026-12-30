// Every text the pet shows the person about Orca, in Spanish, kept here and not in Text.swift so that nothing
// outside this folder names Orca.

extension Text {
    static let orca = "Orca"
    static let orcaIcons = "Con el icono que le da Orca, si destaca el proyecto"
    static let placeOrcaHelp = "Te lleva a su pestaña de Orca."
    static let placeOrcaChatHelp = "Es un chat de Orca, como el de un agente o un bot: te lleva a su pestaña."
    static let placeBotHelp = "Es el chat de un bot de Orca: te lleva a ese bot en Orca."
    static let placeWorkspaceHelp = "Es un proyecto donde trabajó un bot de Orca: te lleva a él en Orca."

    static let bots = "Bots de Orca"
    static let botChats = "Mostrar los chats de los bots"
    static let botAgents = "Mostrar sus agentes"
    static let botPicture = "Imagen del bot"
    static let botMarks = "Marcar a sus agentes con la imagen del bot"
    static let botOwnTab = "Los bots y sus agentes, en su propia pestaña"
    static let botGroups = "Agrupar cada bot con sus chats y agentes"
    static let botSupervises = "Un bot que supervisa agentes cuenta como trabajando"
    static let botAgentCalls = "Avisar también cuando acaba un agente de un bot"
    static let botOpens = "Abrir la mascota al empezar una sesión de un bot"

    static let botSoleChat = "El chat del bot en su línea, aunque sea el único"
    static let botClosed = "También los chats y agentes cerrados"
    static let botAgentIcons = "Icono del proyecto de cada agente"
    static let botSidebar = "Solo los chats de la barra de Orca, en su orden"
    static let botWorkspaces = "Los proyectos del bot sin agente abierto"
    static let botAsks = "Un chat espera solo si te pregunta o te necesita"
    static let botUnread = "En negrita, los chats con novedades sin leer"
    static let botBrief = "Solo el tiempo en los chats en reposo"

    /// As Orca calls a bot's main chat, whatever the language.
    static let botHomeChat = "Home Chat"
    static let botTab = "Bots"
    static let botTabEmpty = "Ningún bot con chats"
    static let botTabHelp = "Los bots de Orca con sus chats y agentes, que no salen en las otras: primero los que te "
        + "esperan, y luego en el orden de Orca. Un punto en la pestaña avisa de que alguno te espera, del color del "
        + "número de la mascota: marrón, o rojo si alguno te necesita para seguir."

    static let botRow = "Su fila"
    static let botRowHelp = "Cada bot va con los chats que Orca tiene en su barra, el principal con una casa y "
        + "primero, y bajo cada uno los agentes que puso a trabajar y los proyectos donde ya no tiene ninguno. Un chat "
        + "te espera si te pregunta algo, si tiene un asunto que Orca marca como que te necesita o si acabó con un "
        + "error de la API; si solo ha acabado, su nombre va en negrita hasta que lo lees en Orca. El bot cuenta como "
        + "una sesión: espera si él o alguno de ellos te necesita. Mientras supervisa a un agente que trabaja, cuenta "
        + "como trabajando. La flecha lo pliega a una fila."
    static let botAgentHelpName = "Sus agentes"
    static let botAgentHelp = "Punto naranja: trabaja. Onda amarilla: acabó su turno, pero dejó algo en marcha. Verde: "
        + "ha terminado y se lo cuenta al bot, así que no te avisa. Rojo: te necesita. Gris: cerrado. Al final de la "
        + "línea, el icono que Orca da a su proyecto. Los ajustes de «Bots de Orca» cambian todo esto."
}
