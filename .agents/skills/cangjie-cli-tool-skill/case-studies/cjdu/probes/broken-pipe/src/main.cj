package cjdu_broken_pipe_probe

main(): Int64 {
    for (index in 0..100000) {
        println("broken-pipe-probe line ${index}: 0123456789012345678901234567890123456789")
    }
    return 0
}
