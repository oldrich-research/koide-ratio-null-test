# The random numbers behind the draws: julia draws.jl OUTFILE SEED...   (Julia 1.12.6, MersenneTwister)
using Random
open(ARGS[1], "w") do io
    println(io, "seed\tindex\tu")
    for s in ARGS[2:end]
        rng = MersenneTwister(parse(Int, s))
        for i in 1:1024; println(io, s, '\t', i, '\t', rand(rng)); end
    end
end
