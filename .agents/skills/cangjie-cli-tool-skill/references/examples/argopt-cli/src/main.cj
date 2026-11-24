package argopt_cli

import std.argopt.*

main(args: Array<String>): Int64 {
    let specs = [
        ArgumentSpec.Short(r'h', ArgumentMode.NoValue),
        ArgumentSpec.Long("output", ArgumentMode.RequiredValue)
    ]

    try {
        let parsed = parseArguments(args, specs)
        println("options=${parsed.options.size}")
        for (value in parsed.nonOptions) {
            println("operand=${value}")
        }
        return 0
    } catch (e: ArgumentParseException) {
        eprintln("argument error: ${e.message}")
        return 2
    }
}
