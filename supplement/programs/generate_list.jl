#!/usr/bin/env julia
# Generate a list of expressions, cost level by cost level.
#   julia -t 24 -O3 --check-bounds=no generate_list.jl A  COST OUTFILE     Grammar A
#   julia ... generate_list.jl A0 COST OUTFILE                             Grammar A without the three mass ratios
#   julia ... generate_list.jl B  COST OUTFILE                             Grammar B as it was run
#   julia ... generate_list.jl B7 COST OUTFILE                             Grammar B with the correct logarithm of 7
# OUTFILE gets cost, value and stored text of every expression kept. Julia 1.12.6 and 24 threads were used:
# the pruning works per thread, so another number of threads can keep other expressions.
# Everything between "Config" and "Main" is the code of the runs of May and October 2026; removed are parts that
# belong to another study, names of files, and checkpoints. Main is new.
using Base.Threads

# === Config ===
const PER_GROUP_LIMIT = 12
const MANTISSA_BINS = 16
const LOG10_BIN_SCALE = 8
const SOFT_TOTAL_LIMIT = 200_000
const SOFT_TOTAL_GROUP_TRIM = 8

const POWERS = Dict{Int,Int}(2 => 1, 3 => 2, -1 => 1, -2 => 2, -3 => 3)
const UNARY_OPS = Dict{String,Int}("exp" => 3, "log" => 3)
const BIN_OPS = Dict{String,Int}("add" => 1, "sub" => 1, "mul" => 1, "div" => 1)

const SKIP_IDENTITY_INFLATION = get(ENV, "SKIP_IDENTITY_INFLATION", "1") == "1"
const USE_CHEAP_GROUP_GATE = get(ENV, "USE_CHEAP_GROUP_GATE", "1") == "1"
const GROUP_GATE_KEEP = parse(Int, get(ENV, "GROUP_GATE_KEEP", string(PER_GROUP_LIMIT * 4)))

const ALPHA = 1.0 / 137.035999084
const MP_ME = 1836.15267343
const MMU_ME = 206.7682827
const MTAU_ME = 3477.23

# === Expr struct ===
struct Expr
    form::Any
    text::String
    cost::Int
    value::Float64
    root::String
    exact_cost::Int
    group_key::Tuple{String,Int,Int,String}  # cached bounded_group_key
end

expr_sort_key(e::Expr) = (e.cost, length(e.text), e.text, abs(e.value))
better_expr(a::Expr, b::Expr) = expr_sort_key(a) < expr_sort_key(b)

# === Helpers ===
finite(x::Float64) = isfinite(x) && abs(x) <= 1e300

function bcost(n::Int)
    max(1, ceil(Int, log2(abs(n) + 1)))
end

qcost(p::Int, q::Int) = bcost(p) + bcost(q)

@inline function make_expr(form, text::String, cost::Int, value::Float64, root::String)
    gk = bounded_group_key(value, root)
    Expr(form, text, cost, value, root, cost, gk)
end

# === Canonical forms ===
# Flatten nested mul/add, collect terms, sort, rebuild canonical tuple.
function _flatten_op(tag::String, form)
    items = Any[]
    if form isa Tuple && length(form) >= 1 && form[1] == tag
        for i in 2:length(form)
            push!(items, form[i])
        end
    else
        push!(items, form)
    end
    items
end

function _canon_op(tag::String, a, b)
    items = vcat(_flatten_op(tag, a), _flatten_op(tag, b))
    sort!(items, by=hash)
    (tag, items...)
end

canon_mul(a, b) = _canon_op("mul", a, b)
canon_add(a, b) = _canon_op("add", a, b)

# === Expression constructors ===
function try_pow(expr::Expr, k::Int)
    if expr.value == 0.0 && k < 0
        return nothing
    end
    if expr.value < 0.0 && !(k in (-3, -2, -1, 2, 3))
        return nothing
    end
    value = expr.value^k
    !finite(value) && return nothing
    if expr.form isa Tuple && length(expr.form) >= 2 && expr.form[1] == "pow"
        base, prior_k = expr.form[2], expr.form[3]
        next_k = prior_k * k
        if haskey(POWERS, next_k)
            return make_expr(("pow", base, next_k), "($(expr.text))^$k",
                             expr.cost + POWERS[k], value, "pow")
        end
    end
    make_expr(("pow", expr.form, k), "($(expr.text))^$k",
              expr.cost + POWERS[k], value, "pow")
end

function try_unary(op::String, expr::Expr)
    if op == "log"
        expr.value <= 0.0 && return nothing
        value = log(expr.value)
        !finite(value) && return nothing
        # disabled log(exp(x))→x simplification — it returned correct value
        # but kept the outer text "exp(x)" instead of reconstructing inner text.
        # The cost reduction (no extra cost) was also suspicious.
        return make_expr(("log", expr.form), "log($(expr.text))",
                         expr.cost + UNARY_OPS[op], value, "log")
    end
    if op == "exp"
        if expr.value < -50.0 || expr.value > 50.0
            return nothing
        end
        value = exp(expr.value)
        !finite(value) && return nothing
        # disabled exp(log(x))→x simplification — same text mismatch bug.
        return make_expr(("exp", expr.form), "exp($(expr.text))",
                         expr.cost + UNARY_OPS[op], value, "exp")
    end
    nothing
end

function try_bin(op::String, left::Expr, right::Expr)
    if op == "mul"
        left.value == 1.0 && return make_expr(right.form, right.text, left.cost + right.cost + 1, right.value, "mul_id")
        right.value == 1.0 && return make_expr(left.form, left.text, left.cost + right.cost + 1, left.value, "mul_id")
        value = left.value * right.value
        !finite(value) && return nothing
        form = canon_mul(left.form, right.form)
        t1, t2 = left.text, right.text
        text = t1 < t2 ? "$t1 * $t2" : "$t2 * $t1"
        return make_expr(form, text, left.cost + right.cost + 1, value, "mul")
    end
    if op == "div"
        right.value == 0.0 && return nothing
        value = left.value / right.value
        !finite(value) && return nothing
        return make_expr(("div", left.form, right.form), "($(left.text))/($(right.text))",
                         left.cost + right.cost + 1, value, "div")
    end
    if op == "add"
        value = left.value + right.value
        !finite(value) && return nothing
        form = canon_add(left.form, right.form)
        t1, t2 = left.text, right.text
        text = t1 < t2 ? "$t1 + $t2" : "$t2 + $t1"
        return make_expr(form, text, left.cost + right.cost + 1, value, "add")
    end
    if op == "sub"
        value = left.value - right.value
        !finite(value) && return nothing
        return make_expr(("sub", left.form, right.form), "($(left.text))-($(right.text))",
                         left.cost + right.cost + 1, value, "sub")
    end
    nothing
end

# === Cheap validity check (no allocation, inline) ===
@inline function _cheap_bin_valid_value(op::String, lv::Float64, rv::Float64)::Float64
    if op == "mul"
        if SKIP_IDENTITY_INFLATION && (lv == 1.0 || rv == 1.0)
            return NaN
        end
        return lv * rv
    elseif op == "div"
        if rv == 0.0 || (SKIP_IDENTITY_INFLATION && rv == 1.0)
            return NaN
        end
        return lv / rv
    elseif op == "add"
        if SKIP_IDENTITY_INFLATION && (lv == 0.0 || rv == 0.0)
            return NaN
        end
        return lv + rv
    elseif op == "sub"
        if SKIP_IDENTITY_INFLATION && rv == 0.0
            return NaN
        end
        return lv - rv
    end
    return NaN
end

# === Group-gate cheap candidate struct ===
struct CheapCand
    lc::Int16
    rc::Int16
    li::Int32
    ri::Int32
    text_len::Int32
    abs_value::Float64
end

const CheapGroupKey = Tuple{String,Int,Int,String}

@inline function _cheap_better(a::CheapCand, b::CheapCand)::Bool
    if a.text_len != b.text_len
        return a.text_len < b.text_len
    end
    return a.abs_value < b.abs_value
end

function _push_cheap!(d::Dict{CheapGroupKey,Vector{CheapCand}}, key::CheapGroupKey, cand::CheapCand, keep::Int)
    vec = get!(Vector{CheapCand}, d, key)
    if length(vec) < keep
        push!(vec, cand)
        return
    end
    worst_i = 1
    worst = vec[1]
    @inbounds for i in 2:length(vec)
        vi = vec[i]
        if _cheap_better(worst, vi)
            worst_i = i
            worst = vi
        end
    end
    if _cheap_better(cand, worst)
        vec[worst_i] = cand
    end
end

# === Base atoms ===
function base_atoms_A(with_mass_ratios::Bool)
    atoms = Expr[]
    for p in 1:5, q in 1:5
        value = p / q
        if 0.2 <= value <= 5.0
            text = q == 1 ? string(p) : "$p/$q"
            push!(atoms, make_expr(("rat", p, q), text, qcost(p, q), value, "rat"))
        end
    end
    push!(atoms, make_expr(("const", "pi"), "pi", 3, Float64(pi), "const"))
    push!(atoms, make_expr(("const", "e"), "e", 3, Float64(ℯ), "const"))
    push!(atoms, make_expr(("const", "alpha"), "alpha", 4, ALPHA, "const"))
    with_mass_ratios && push!(atoms, make_expr(("const", "mp_me"), "mp/me", 8, MP_ME, "mass_ratio"))
    with_mass_ratios && push!(atoms, make_expr(("const", "mmu_me"), "mmu/me", 8, MMU_ME, "mass_ratio"))
    with_mass_ratios && push!(atoms, make_expr(("const", "mtau_me"), "mtau/me", 8, MTAU_ME, "mass_ratio"))
    # Dedup by form
    seen = Dict{Any,Expr}()
    for a in atoms
        get!(seen, a.form, a)
    end
    collect(values(seen))
end

# Atoms of Grammar B, as they were entered in May 2026. The value of log(7) is wrong: 1.9459101490553132 is right.
function base_atoms_B(correct_log7::Bool)
    atoms = [a for a in base_atoms_A(false) if a.text != "alpha"]   # alpha was entered as a decimal number here
    for (name, text, cost, value, root) in (
        ("alpha", "alpha", 4, 7.2973525693e-3, "const"),
        ("log_2", "log(2)", 5, 0.6931471805599453, "log_const"), ("log_3", "log(3)", 5, 1.0986122886681098, "log_const"),
        ("log_5", "log(5)", 5, 1.6094379124341003, "log_const"), ("log_7", "log(7)", 6, correct_log7 ? log(7) : 1.9459101090932196, "log_const"),
        ("zeta_2", "zeta(2)", 5, 1.6449340668482264, "zeta_const"), ("euler_gamma", "gamma", 5, 0.5772156649015329, "math_const"),
        ("catalan", "K_catalan", 6, 0.9159655941772190, "math_const"))
        push!(atoms, make_expr(("const", name), text, cost, value, root))
    end
    atoms
end

function atoms_by_cost(atoms)
    grouped = Dict{Int,Vector{Expr}}()
    for e in atoms
        vec = get!(() -> Expr[], grouped, e.cost)
        push!(vec, e)
    end
    grouped
end

# === Bounded Frontier ===
@inline @fastmath function bounded_group_key(value::Float64, root::String)
    value == 0.0 && return ("z", 0, 0, root)
    magnitude = abs(value)
    log10_mag = log10(magnitude)
    exponent = floor(Int, log10_mag)
    mantissa = 10.0^(log10_mag - exponent)
    sgn = value > 0.0 ? "p" : "n"
    exponent_bin = floor(Int, log10_mag * LOG10_BIN_SCALE)
    mantissa_bin = max(0, min(MANTISSA_BINS - 1,
                              floor(Int, (mantissa - 1.0) / 9.0 * MANTISSA_BINS)))
    (sgn, exponent_bin, mantissa_bin, root)
end

# GroupKey = Tuple{String, Int, Int, String} — concrete, efficient Dict key.
# Inner key = Any (the form tuple) — heterogeneous by nature, only used for dedup.

mutable struct BoundedFrontier
    by_group::Dict{Tuple{String,Int,Int,String}, Dict{Any, Expr}}
    total::Int
end

BoundedFrontier() = BoundedFrontier(Dict{Tuple{String,Int,Int,String}, Dict{Any,Expr}}(), 0)

function _trim_group!(bf::BoundedFrontier, key, keep_limit::Int)
    group = get(bf.by_group, key, nothing)
    (group === nothing || isempty(group)) && return
    sorted = sort!(collect(values(group)),
                   by=e -> (length(e.text), abs(e.value), e.text))
    keep = sorted[1:min(keep_limit, length(sorted))]
    new_group = Dict{Any,Expr}(e.form => e for e in keep)
    bf.total += length(new_group) - length(group)
    bf.by_group[key] = new_group
end

function _soft_trim!(bf::BoundedFrontier)
    for (key, group) in bf.by_group
        length(group) > SOFT_TOTAL_GROUP_TRIM || continue
        _trim_group!(bf, key, SOFT_TOTAL_GROUP_TRIM)
    end
end

@inline function offer!(bf::BoundedFrontier, expr::Expr)
    key = expr.group_key
    group = get!(Dict{Any,Expr}, bf.by_group, key)
    prev = get(group, expr.form, nothing)
    if prev === nothing
        group[expr.form] = expr
        bf.total += 1
    elseif better_expr(expr, prev)
        group[expr.form] = expr
    end
    if length(group) > PER_GROUP_LIMIT * 2
        _trim_group!(bf, key, PER_GROUP_LIMIT)
    end
    if bf.total > SOFT_TOTAL_LIMIT
        _soft_trim!(bf)
    end
end

function frontier_values(bf::BoundedFrontier)
    out = Expr[]
    for group in values(bf.by_group)
        append!(out, values(group))
    end
    sort!(out, by=expr_sort_key)
end

function merge_frontier!(main::BoundedFrontier, other::BoundedFrontier)
    for (key, other_group) in other.by_group
        main_group = get!(Dict{Any,Expr}, main.by_group, key)
        for (form, expr) in other_group
            prev = get(main_group, form, nothing)
            if prev === nothing
                main_group[form] = expr
                main.total += 1
            elseif better_expr(expr, prev)
                main_group[form] = expr
            end
        end
        if length(main_group) > PER_GROUP_LIMIT * 2
            _trim_group!(main, key, PER_GROUP_LIMIT)
        end
    end
    if main.total > SOFT_TOTAL_LIMIT
        _soft_trim!(main)
    end
end

# Fast merge without global soft-trim — defers _soft_trim! to batch end
function merge_frontier_fast!(main::BoundedFrontier, other::BoundedFrontier)
    for (key, other_group) in other.by_group
        main_group = get!(Dict{Any,Expr}, main.by_group, key)
        for (form, expr) in other_group
            prev = get(main_group, form, nothing)
            if prev === nothing
                main_group[form] = expr
                main.total += 1
            elseif better_expr(expr, prev)
                main_group[form] = expr
            end
        end
        if length(main_group) > PER_GROUP_LIMIT * 2
            _trim_group!(main, key, PER_GROUP_LIMIT)
        end
    end
end

# Parallel merge: split thread frontiers into groups, merge each in parallel
function parallel_merge_frontiers!(main::BoundedFrontier, frontiers::Vector{BoundedFrontier})
    n = length(frontiers)
    if n <= 3
        for tf in frontiers
            merge_frontier_fast!(main, tf)
        end
        main.total > SOFT_TOTAL_LIMIT && _soft_trim!(main)
        return
    end
    n_merge = min(nthreads(), 8)
    chunk_size = cld(n, n_merge)
    partials = [BoundedFrontier() for _ in 1:n_merge]
    Threads.@threads :static for gi in 1:n_merge
        start_idx = (gi - 1) * chunk_size + 1
        end_idx = min(gi * chunk_size, n)
        start_idx > n && continue
        for i in start_idx:end_idx
            merge_frontier_fast!(partials[gi], frontiers[i])
        end
    end
    for p in partials
        merge_frontier_fast!(main, p)
    end
    main.total > SOFT_TOTAL_LIMIT && _soft_trim!(main)
end

# === Enumerate one cost level (multi-threaded binary ops) ===
function enumerate_cost!(by_cost::Dict{Int,Vector{Expr}}, cost::Int, grouped_atoms::Dict)
    frontier = BoundedFrontier()
    raw_gen = Threads.Atomic{Int}(0)
    total_pool = sum(length(v) for v in values(by_cost); init=0)
    w("cost=$cost starting... pool=$total_pool")

    # Atoms at this cost
    for expr in get(grouped_atoms, cost, Expr[])
        Threads.atomic_add!(raw_gen, 1)
        offer!(frontier, expr)
    end

    # Unary ops (parallel — each expression independent)
    for (op, op_cost) in UNARY_OPS
        src = cost - op_cost
        (src <= 0 || !haskey(by_cost, src)) && continue
        exprs = by_cost[src]
        n_u = length(exprs)
        n_u == 0 && continue
        n_th_u = min(nthreads(), n_u)
        u_chunk_size = max(1, cld(n_u, n_th_u))
        u_frontiers = [BoundedFrontier() for _ in 1:n_th_u]
        u_counts = zeros(Int, n_th_u)
        Threads.@threads :static for ci in 1:n_th_u
            tf = u_frontiers[ci]
            local_count = 0
            start_idx = (ci - 1) * u_chunk_size + 1
            end_idx = min(ci * u_chunk_size, n_u)
            for i in start_idx:end_idx
                candidate = try_unary(op, exprs[i])
                if candidate !== nothing && candidate.cost == cost
                    local_count += 1
                    offer!(tf, candidate)
                end
            end
            u_counts[ci] = local_count
        end
        Threads.atomic_add!(raw_gen, sum(u_counts))
        for tf in u_frontiers; merge_frontier_fast!(frontier, tf); end
    end

    # Powers (parallel — each expression independent)
    for (k, k_cost) in POWERS
        src = cost - k_cost
        (src <= 0 || !haskey(by_cost, src)) && continue
        exprs = by_cost[src]
        n_p = length(exprs)
        n_p == 0 && continue
        n_th_p = min(nthreads(), n_p)
        p_chunk_size = max(1, cld(n_p, n_th_p))
        p_frontiers = [BoundedFrontier() for _ in 1:n_th_p]
        p_counts = zeros(Int, n_th_p)
        Threads.@threads :static for ci in 1:n_th_p
            tf = p_frontiers[ci]
            local_count = 0
            start_idx = (ci - 1) * p_chunk_size + 1
            end_idx = min(ci * p_chunk_size, n_p)
            for i in start_idx:end_idx
                candidate = try_pow(exprs[i], k)
                if candidate !== nothing && candidate.cost == cost
                    local_count += 1
                    offer!(tf, candidate)
                end
            end
            p_counts[ci] = local_count
        end
        Threads.atomic_add!(raw_gen, sum(p_counts))
        for tf in p_frontiers; merge_frontier_fast!(frontier, tf); end
    end

    # Binary ops — group-gate: two-pass cheap numeric pre-filter per bounded group
    for (op, op_cost) in BIN_OPS
        pair_list = Tuple{Int,Int}[]
        for lc in 1:(cost-1)
            rc = cost - op_cost - lc
            rc < 1 && continue
            (op in ("mul", "add") && lc > rc) && continue
            haskey(by_cost, lc) && haskey(by_cost, rc) && push!(pair_list, (lc, rc))
        end
        isempty(pair_list) && continue

        work_items = Tuple{Int,Int,Int}[]
        for (lc, rc) in pair_list
            lefts = by_cost[lc]
            sizehint!(work_items, length(work_items) + length(lefts))
            for li in eachindex(lefts)
                push!(work_items, (lc, rc, li))
            end
        end

        n_work = length(work_items)
        n_th = min(nthreads(), max(1, n_work))
        n_work > 1000 && w("  bin_op=$op n_work=$n_work n_th=$n_th gate=$(USE_CHEAP_GROUP_GATE) keep=$(GROUP_GATE_KEEP)")
        chunk_size = max(1, cld(n_work, n_th))
        thread_frontiers = [BoundedFrontier() for _ in 1:n_th]
        bin_counts = zeros(Int, n_th)
        gate_counts = zeros(Int, n_th)
        chunks = [chunk_start:min(chunk_start + chunk_size - 1, n_work)
                  for chunk_start in 1:chunk_size:n_work]

        Threads.@threads :static for ci in 1:length(chunks)
            tf = thread_frontiers[ci]
            local_raw = 0

            if USE_CHEAP_GROUP_GATE
                gate = Dict{CheapGroupKey,Vector{CheapCand}}()

                # Pass 1: numeric-only bounded candidate gate.
                for idx in chunks[ci]
                    lc, rc, li = work_items[idx]
                    lefts = by_cost[lc]
                    rights = by_cost[rc]
                    left = lefts[li]
                    lv = left.value
                    start_ri = (op in ("mul", "add") && lc == rc) ? li : firstindex(rights)
                    @inbounds for ri in start_ri:lastindex(rights)
                        right = rights[ri]
                        value = _cheap_bin_valid_value(op, lv, right.value)
                        finite(value) || continue
                        local_raw += 1
                        gk = bounded_group_key(value, op)
                        tlen = length(left.text) + length(right.text) + 5
                        cc = CheapCand(Int16(lc), Int16(rc), Int32(li), Int32(ri), Int32(tlen), abs(value))
                        _push_cheap!(gate, gk, cc, GROUP_GATE_KEEP)
                    end
                end

                # Pass 2: materialize only candidates kept by the cheap gate.
                local_gate_count = 0
                for vec in values(gate)
                    for cc in vec
                        left = by_cost[Int(cc.lc)][Int(cc.li)]
                        right = by_cost[Int(cc.rc)][Int(cc.ri)]
                        candidate = try_bin(op, left, right)
                        if candidate !== nothing && candidate.cost == cost
                            local_gate_count += 1
                            offer!(tf, candidate)
                        end
                    end
                end
                gate_counts[ci] = local_gate_count
            else
                for idx in chunks[ci]
                    lc, rc, li = work_items[idx]
                    lefts = by_cost[lc]
                    rights = by_cost[rc]
                    left = lefts[li]
                    start_ri = (op in ("mul", "add") && lc == rc) ? li : firstindex(rights)
                    @inbounds for ri in start_ri:lastindex(rights)
                        right = rights[ri]
                        value = _cheap_bin_valid_value(op, left.value, right.value)
                        finite(value) || continue
                        local_raw += 1
                        candidate = try_bin(op, left, right)
                        if candidate !== nothing && candidate.cost == cost
                            offer!(tf, candidate)
                        end
                    end
                end
                gate_counts[ci] = local_raw
            end

            bin_counts[ci] = local_raw
        end

        Threads.atomic_add!(raw_gen, sum(bin_counts))
        w("  bin_op=$op raw_valid=$(sum(bin_counts)) materialized=$(sum(gate_counts))")
        parallel_merge_frontiers!(frontier, thread_frontiers)
    end

    shell = frontier_values(frontier)
    by_cost[cost] = shell
    raw_gen[], shell
end

# === Main ===
w(message) = (println(message); flush(stdout))
function main(which, cap, outfile)
    atoms = which == "A" ? base_atoms_A(true) : which == "A0" ? base_atoms_A(false) :
            which == "B" ? base_atoms_B(false) : which == "B7" ? base_atoms_B(true) : error("list must be A, A0, B or B7")
    grouped = atoms_by_cost(atoms)
    by_cost = Dict{Int,Vector{Expr}}()
    for cost in 1:cap
        t0 = time()
        raw, shell = enumerate_cost!(by_cost, cost, grouped)
        w("cost=$cost offered=$raw kept=$(length(shell)) seconds=$(round(time() - t0, digits=1))")
    end
    open(outfile, "w") do io
        println(io, "cost\tvalue\ttext")
        for cost in 1:cap, e in by_cost[cost]
            println(io, e.cost, "\t", e.value, "\t", e.text)
        end
    end
end
main(ARGS[1], parse(Int, ARGS[2]), ARGS[3])
