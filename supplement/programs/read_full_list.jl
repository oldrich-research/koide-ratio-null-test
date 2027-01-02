# Read a frozen expression pool; write (1) counts per cost and sign for the whole pool,
# (2) every expression with 0.1 < value < 1.1, with its formula written out from the stored tree,
# (3) cost and value of every positive expression, as two binary columns.
# usage: julia extract.jl POOL OUTDIR LABEL
using Serialization
struct Expr
    form::Any
    text::String
    cost::Int
    value::Float64
    root::String
    exact_cost::Int
    group_key::Tuple{String,Int,Int,String}
end
const NAMES = Dict{String,String}("pi"=>"pi","e"=>"e","alpha"=>"alpha","mp_me"=>"mp_me","mmu_me"=>"mmu_me","mtau_me"=>"mtau_me",
    "log_2"=>"log(2)","log_3"=>"log(3)","log_5"=>"log(5)","log_7"=>"log(7)","zeta_2"=>"zeta2",
    "euler_gamma"=>"gamma","catalan"=>"catalan")
# getfield/nfields and @nospecialize: the trees are nested tuples, each of its own type
function show_tree(@nospecialize(f))::String
    t = getfield(f, 1)::String
    if t == "rat"
        p, q = getfield(f, 2)::Int, getfield(f, 3)::Int
        return q == 1 ? string(p) : "($p/$q)"
    end
    t == "const" && return NAMES[getfield(f, 2)::String]
    t == "pow"   && return "(" * show_tree(getfield(f, 2)) * "^(" * string(getfield(f, 3)::Int) * "))"
    (t == "exp" || t == "log") && return t * "(" * show_tree(getfield(f, 2)) * ")"
    parts = String[show_tree(getfield(f, i)) for i in 2:nfields(f)]
    t == "add" && return "(" * join(sort!(parts), " + ") * ")"
    t == "mul" && return "(" * join(sort!(parts), " * ") * ")"
    t == "sub" && return "(" * parts[1] * " - " * parts[2] * ")"
    t == "div" && return "(" * parts[1] * " / " * parts[2] * ")"
    error("unknown node $t")
end
function main(pool, out, label)
    data = deserialize(pool)["by_cost"]::Dict{Int,Vector{Expr}}
    costs = sort!(collect(keys(data)))
    open(joinpath(out, "$(label)_shells.tsv"), "w") do io
        println(io, "cost\tkept\tpositive\tnegative\tzero\twith_mass_ratio")
        for c in costs
            es = data[c]
            println(io, join((c, length(es), count(e->e.value>0,es), count(e->e.value<0,es), count(e->e.value==0,es), count(e->occursin("/me",e.text),es)), '\t'))
        end
    end
    open(joinpath(out, "$(label)_slice.tsv"), "w") do io
        println(io, "cost\tvalue\tformula\tstored_label")
        for c in costs, e in data[c]
            e.cost == c || error("cost mismatch")
            0.1 < e.value < 1.1 || continue
            println(io, c, '\t', e.value, '\t', show_tree(e.form), '\t', e.text)
        end
    end
    open(joinpath(out, "$(label)_positive.bin"), "w") do io
        for c in costs, e in data[c]
            e.value > 0 && write(io, Float64(c), e.value)
        end
    end
    println(label, " done")
end
main(ARGS...)
