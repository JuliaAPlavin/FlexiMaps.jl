using TestItems
using TestItemRunner
@run_package_tests


@testitem "filtermap" begin
    using AxisKeys
    using OffsetArrays

    X = 1:10
    Y = @inferred filtermap(x -> x % 3 == 0 ? Some(x^2) : nothing, X)
    @test Y == [9, 36, 81]
    @test typeof(Y) == Vector{Int}

    @test (@inferred filtermap(x -> x % 3 == 0 ? x^2 : nothing, X)) == [9, 36, 81]
    @test (@inferred filtermap(x -> x % 3 == 0 ? Some(nothing) : nothing, X)) == [nothing, nothing, nothing]

    @test filtermap(x -> x % 3 == 0 ? Some(x^2) : nothing, (1, 2, 3, 4, 5, 6)) === (9, 36)
    @test (@inferred filtermap(((i, x),) -> i == 2 || x == 3 ? x^2 : nothing, enumerate(X))) == [4, 9]

    @test (@inferred filtermap(x -> isodd(x) ? Some(x^2) : nothing, OffsetArray([1, 2, 3], 5)))::Vector{Int} == [1, 9]
    @test_broken filtermap(x -> isodd(x) ? Some(x^2) : nothing, KeyedArray([1, 2, 3], x=[10, 20, 30]))::KeyedArray == KeyedArray([1, 9], x=[10, 30])

    @test (@inferred filtermap(x -> x % 3 == 0 ? Some(x^2) : nothing, [1 2 3; 4 5 6])) == [9, 36]

    @test (@inferred filtermap(x -> x[1] == x[2] ? x[1] : nothing, Iterators.product(1:3, 1.:3.))) == [1, 2, 3]
end

@testitem "flatmap only outer func" begin
    using StructArrays

    @test @inferred(flatmap(i->1:i, 1:3))::Vector{Int} == [1, 1,2, 1,2,3]
    @test @inferred(flatmap(i->1:i, 0:3))::Vector{Int} == [1, 1,2, 1,2,3]
    @test @inferred(flatmap(i -> i == 0 ? [nothing] : 1:i, 0:3))::Vector{Union{Int,Nothing}} == [nothing, 1, 1,2, 1,2,3]

    @test @inferred(flatmap(i -> StructVector(a=1:i), [2, 3])).a::Vector{Int} == [1, 2, 1, 2, 3]
    @test (flatmap(i -> StructVector(a=1:i), Any[2, 3])).a::Vector{Int} == [1, 2, 1, 2, 3]
    @test (flatmap(i -> i > 10 ? 123 : StructVector(a=1:i), Any[2, 3])).a::Vector{Int} == [1, 2, 1, 2, 3]

    let
        cnt = Ref(0)
        @test flatmap(i -> [cnt[] += 1], 1:3)::Vector{Int} == [1, 2, 3]
        @test cnt[] == 3
    end

    @test @inferred(flatmap(i -> (j for j in 1:i), (i for i in 1:3)))::Vector{Int} == [1, 1,2, 1,2,3]
    @test @inferred(flatmap(i -> 1:i, [1 3; 2 4]))::Vector{Int} == [1, 1,2, 1,2,3, 1,2,3,4]
    @test @inferred(flatmap(i -> reshape(1:i, 2, :), [2, 4]))::Vector{Int} == [1, 2, 1, 2, 3, 4]

    @test @inferred(flatmap(i -> 1:i, [1][1:0]))::Vector{Int} == []
    @test @inferred(flatmap(i -> collect(1:i), [1][1:0]))::Vector{Int} == []
    @test @inferred(flatmap(i -> (j for j in 1:i), (i for i in 1:0)))::Vector{Int} == []

    @test @inferred(flatmap(ix -> @view(ix[begin:end-1]), Vector{Int}[]))::Vector{Int} == []
    let f = av -> StructArray(x = @view(av[begin:end-1]))
        nonempty = @inferred flatmap(f, [[1, 2, 3], [4, 5]])
        @test nonempty.x == [1, 2, 4]
        empty_ = @inferred flatmap(f, Vector{Int}[])
        @test empty_.x == []
        @test typeof(empty_) == typeof(nonempty)
    end

    X = [(a=[1, 2],), (a=[3, 4],)]
    out = Int[]
    @test flatmap!(x -> x.a, out, X) === out == [1, 2, 3, 4]

    en = enumerate([3, 4, 5])
    @test flatmap(((i, x),) -> 1:x, en) == [1,2,3, 1,2,3,4, 1,2,3,4,5]
    @test flatmap(((i, x),) -> i < 2 ? Vector{Int}(1:x) : Vector{Any}(1:x), en) == [1,2,3, 1,2,3,4, 1,2,3,4,5]
    en = enumerate(Any[3, 4, 5])
    @test flatmap(((i, x),) -> 1:x, en) == [1,2,3, 1,2,3,4, 1,2,3,4,5]
    @test flatmap(((i, x),) -> i < 2 ? Vector{Int}(1:x) : Vector{Any}(1:x), en) == [1,2,3, 1,2,3,4, 1,2,3,4,5]
    en = enumerate(Int[])
    @test flatmap(((i, x),) -> 1:x, en) == []
    @test flatmap(((i, x),) -> i < 2 ? Vector{Int}(1:x) : Vector{Any}(1:x), en) == []
    en = enumerate([])
    @test flatmap(((i, x),) -> 1:x, en) == []
    @test flatmap(((i, x),) -> i < 2 ? Vector{Int}(1:x) : Vector{Any}(1:x), en) == []
end

@testitem "similar - SubArray type piracy" begin
    using OffsetArrays

    V = typeof(view([1, 2, 3], 1:2))
    @test similar(V, 0) isa Vector{Int}
    @test similar(V, (0,)) isa Vector{Int}

    V2 = typeof(view([1 2; 3 4], 1:2, 1:1))
    @test similar(V2, (0, 0)) isa Matrix{Int}

    # column view: ndims(view) = 1 while ndims(parent) = 2
    M = [1 2 3; 4 5 6]
    Vcol = typeof(view(M, :, 1))
    r = similar(Vcol, (3,))
    @test r isa Vector{Int}
    @test size(r) == (3,)
    @test (@inferred flatmap(identity, collect(eachcol(M))[1:0])) == Int[]

    Vnested = typeof(view(view([1, 2, 3, 4, 5], 2:5), 1:2))
    @test similar(Vnested, 0) isa Vector{Int}

    Voffset = typeof(view(OffsetArray([1, 2, 3], -1:1), -1:0))
    @test similar(Voffset, 0) isa Vector{Int}
    @test axes(similar(Voffset, (2,))) == (Base.OneTo(2),)
end

@testitem "flatmap outer & inner func" begin
    using StructArrays

    X = [(a=[1, 2],), (a=[3, 4],)]
    @test @inferred(flatmap(x -> x.a, (x, a) -> (a, sum(x.a)), X)) == [(1, 3), (2, 3), (3, 7), (4, 7)]

    @test @inferred(flatmap(x -> x.a, (x, a) -> (a, sum(x.a)), X[1:0])) == []

    out = Tuple{Int, Int}[]
    @test flatmap!(x -> x.a, (x, a) -> (a, sum(x.a)), out, X) === out == [(1, 3), (2, 3), (3, 7), (4, 7)]

    @test @inferred(flatmap(i -> (j for j in 1:i), (i, j) -> i + j, (i for i in 1:3))) == [2, 3,4, 4,5,6]

    let
        cnt_out = Ref(0)
        cnt_in = Ref(0)
        @test @inferred(flatmap(i -> [cnt_out[] += 1], (i, j) -> (cnt_in[] += 1), 1:3))::Vector{Int} == [1, 2, 3]
        @test cnt_out[] == 3
        @test cnt_in[] == 3
    end

    Y = @inferred flatmap(x -> StructArray(;x.a), (x, a) -> (a, sum(x.a)), X)
    @test Y == [((a=1,), 3), ((a=2,), 3), ((a=3,), 7), ((a=4,), 7)]
    @test Y isa StructArray

    Y = @inferred flatmap(x -> StructArray(;x.a), (x, a) -> (a, sum(x.a)), X[1:0])
    @test Y == []
    @test Y isa StructArray
end

@testitem "flatmap⁻" begin
    using FlexiMaps: flatmap⁻
    using Accessors

    @test @inferred(flatmap⁻(@optic(_.vals), (x, v) -> (;x..., v), [(a=1, vals=[2, 3]), (a=4, vals=[5])])) == [(a=1, v=2), (a=1, v=3), (a=4, v=5)]
    @test @inferred(flatmap⁻(@optic(_.vals), (x, v) -> (;x..., v), [(a=1, vals=[2, 3]), (a=4, vals=[5])][1:0])) == []
end

@testitem "flatten" begin
    using AxisKeys
    using StructArrays
    using StaticArrays
    using JLArrays: jl

    Base.delete_method.(filter(
        m -> nameof(m.module) == :SparseArrays && m.sig == Tuple{typeof(vcat), Union{Number,AbstractVecOrMat{<:Number}}, Vararg{Union{Number,AbstractVecOrMat{<:Number}}}},
        methods(vcat)
    ))

    @test @inferred(flatten([1:1, 1:2, 1:3]))::Vector{Int} == [1, 1,2, 1,2,3]
    @test flatten(Any[1:1, 1:2, 1:3])::Vector{Int} == [1, 1,2, 1,2,3]
    out = Int[]
    @test flatten!(out, [1:1, 1:2, 1:3]) === out == [1, 1,2, 1,2,3]

    @test @inferred(flatten((v for v in [1:1, 1:2, 1:3])))::Vector{Int} == [1, 1,2, 1,2,3]
    @test @inferred(flatten((v for v in [1:1, 1:2, 1:3] if length(v) > 100)))::Vector{Int} == []
    @test @inferred(flatten((v for v in [1:1, 1:2, 1:3] if false)))::Vector{Int} == []
    @test @inferred(flatten([(1, 2), (3, 4)]))::Vector{Int} == [1, 2, 3, 4]
    @test @inferred(flatten([(1, 2), (3,)]))::Vector{Int} == [1, 2, 3]
    @test @inferred(flatten(((1, 2), (3, 4))))::Vector{Int} == [1, 2, 3, 4]
    @test @inferred(flatten(((1, 2), (3,))))::Vector{Int} == [1, 2, 3]
    @test @inferred(flatten(([1, 2], [3, 4])))::Vector{Int} == [1, 2, 3, 4]
    @test @inferred(flatten([(1, :a), (2, :b)]))::Vector{Union{Int64, Symbol}} == [1, :a, 2, :b]
    @test @inferred(flatten(((1, :a), (:b, 2))))::Vector{Union{Int64, Symbol}} == [1, :a, :b, 2]
    @test @inferred(flatten(([1], 2)))::Vector{Int} == [1, 2]

    # should the eltype be promoted at all?
    @test flatten(Union{Vector{Int}, Vector{Float64}}[[1], [2.0]])::Vector{Float64} == [1, 2]
    @test flatten([[1], ["2"]])::Vector == [1, "2"]
    @test @inferred(flatten([Union{Int, Float64}[1], Union{Int, Float64}[2.0]]))::Vector{Union{Int, Float64}} == [1, 2]
    @test @inferred(flatten([Union{Int, Float64}[1, 2.0], Union{Int, Float64}[2.0]]))::Vector{Union{Int, Float64}} == [1, 2, 2]
    @test @inferred(flatten(([1 2], [5.5], (x = false,))))::Vector == [1, 2, 5.5, 0]
    
    @test @inferred(flatten([StructVector(a=[1, 2]), StructVector(a=[1, 2, 3])])).a::Vector{Int} == [1, 2, 1, 2, 3]
    @test @inferred(flatten([view(StructVector(a=[1, 2]), 1:1:2), view(StructVector(a=[1, 2, 3]), 1:1:3)])).a::Vector{Int} == [1, 2, 1, 2, 3]
    @test @inferred(flatten([view(StructVector(a=[1, 2]), 1:1:2)])).a::Vector{Int} == [1, 2]
    @test @inferred(flatten((view(StructVector(a=[1, 2]), 1:1:2),))).a::AbstractVector{Int} == [1, 2] broken=VERSION >= v"1.13"
    @test_broken @inferred(flatten((view(StructVector(a=[1, 2]), 1:1:2), view(StructVector(a=[1, 2]), 1:1:2)))).a::Vector{Int} == [1, 2, 1, 2]
    @test flatten((view(StructVector(a=[1, 2]), 1:1:2), view(StructVector(a=[1, 2]), 1:1:2))).a::Vector{Int} == [1, 2, 1, 2]
    @test flatten(Any[StructVector(a=[1, 2]), StructVector(a=[1, 2, 3])]).a::Vector{Int} == [1, 2, 1, 2, 3]
    @test flatten([StructVector(a=1:2), StructVector(a=1:3)]).a::Vector{Int} == [1, 2, 1, 2, 3]

    @test flatten((SVector(1, 2), SVector(3, 4))) == [1, 2, 3, 4]
    @test flatten(SVector(SVector(1, 2), SVector(3, 4))) == [1, 2, 3, 4]
    @test flatten([jl([1, 2]), jl([3, 4])]) == jl([1, 2, 3, 4])
    @test flatten((jl([1, 2]), jl([3, 4]))) == jl([1, 2, 3, 4])

    a = KeyedArray([1, 2], x=[10, 20])
    b = KeyedArray([1, 2, 3], x=[10, 20, 30])
    @test flatten([a, b])::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test flatmap(x->x, (a, b))::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test a == KeyedArray([1, 2], x=10:10:20)
    @test axiskeys(a) == (10:10:20,)
    @test b == KeyedArray([1, 2, 3], x=10:10:30)

    @test flatten([KeyedArray([1, 2], x=10:10:20), KeyedArray([1, 2, 3], x=10:10:30)])::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test_throws "_out === out" flatten((x for x in [KeyedArray([1, 2], x=10:10:20), KeyedArray([1, 2, 3], x=10:10:30)]))
    @test @inferred(flatten([KeyedArray([1, 2], x=[10, 20]), KeyedArray([1, 2, 3], x=[10, 20, 30])]))::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test flatten(Any[KeyedArray([1, 2], x=[10, 20]), KeyedArray([1, 2, 3], x=[10, 20, 30])])::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test flatten([KeyedArray([1, 2], x=10:10:20), KeyedArray([1.0, 2, 3], x=10:10:30)])::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])
    @test flatten([KeyedArray([1, 2], x=[10, 20]), KeyedArray([1.0, 2, 3], x=[10, 20, 30])])::KeyedArray == KeyedArray([1, 2, 1, 2, 3], x=[10, 20, 10, 20, 30])

    @test @inferred(flatten([[]]))::Vector{Any} == []
    @test @inferred(flatten(Vector{Int}[]))::Vector{Int} == []
    @test @inferred(flatten(()))::Vector{Union{}} == []
    @test @inferred(flatten([StructVector(a=[1, 2])][1:0])) == []
    @test flatten(Any[[]]) == []
    @test flatten([]) == []
    @test @inferred(flatten(())) == []
end

@testitem "flatten parentindices" begin
    using StructArrays

    a = [10, 20, 30, 40, 50]
    avs = [view(a, [2, 5]), view(a, [3, 1, 4])]
    @test @inferred(flatten_parent(avs))::Vector{Int} == a
    @test @inferred(flatmap_parent(av -> 2 .* av, avs))::Vector{Int} == 2 .* a
    @test @inferred(flatmap_parent(av -> 2 .* av, (av for av in avs)))::Vector{Int} == 2 .* a
    @test @inferred(flatmap_parent(av -> StructArray(x=2 .* av), avs)).x == 2 .* a

    let
        nonempty = @inferred flatmap_parent(av -> 2 .* av, avs)
        empty_ = @inferred flatmap_parent(av -> 2 .* av, avs[1:0])
        @test empty_ == []
        @test typeof(empty_) == typeof(nonempty)
    end
    let
        nonempty = @inferred flatmap_parent(av -> StructArray(x=2 .* av), avs)
        empty_ = @inferred flatmap_parent(av -> StructArray(x=2 .* av), avs[1:0])
        @test empty_.x == []
        @test typeof(empty_) == typeof(nonempty)
    end

    @test_throws "same parent" flatmap_parent(av -> 2 .* av, collect.(avs))
    @test_throws "must be covered" flatmap_parent(av -> 2 .* av, avs[1:1])

    let
        cnt = Ref(0)
        @test flatmap_parent(av -> av .+ (cnt[] += 1), avs)::Vector{Int} == [12, 21, 32, 42, 51]
        @test cnt[] == 2
    end
end

@testitem "mapview - arrays" begin
    using FlexiMaps: MappedArray
    using Accessors
    using StaticArrays

    a = [1, 2, 3]
    @test mapview(identity, a) === a
    ma = @inferred mapview(@optic(_ + 1), a)
    @test ma == [2, 3, 4]
    @test ma isa AbstractVector{Int}
    @test @inferred(ma[3]) == 4
    @test @inferred(ma[CartesianIndex(3)]) == 4
    @test @inferred(ma[2:3])::MappedArray == [3, 4]
    @test @inferred(map(x -> x * 2, ma))::Vector{Int} == [4, 6, 8]
    @test reverse(ma)::MappedArray == [4, 3, 2]
    @test view(ma, 2:3)::SubArray == [3, 4]

    @test size(similar(ma, 3)::Vector{Int}) == (3,)
    @test size(similar(mapview(float, a), 3)::Vector{Float64}) == (3,)
    @test size(similar(typeof(ma), 3)::Vector{Int}) == (3,)
    @test size(similar(typeof(mapview(float, a)), 3)::Vector{Float64}) == (3,)
    
    # ensure we get a view
    a[2] = 20
    @test ma == [2, 21, 4]

    ma[3] = 11
    ma[1:2] = [21, 31]
    push!(ma, 101)
    @test a == [20, 30, 10, 100]
    @test ma == [21, 31, 11, 101]

    ma = @inferred mapview(x -> (; x=x + 1), a)
    @test mapview(@optic(_.x), ma)::MappedArray{Int} == [21, 31, 11, 101]
    @test parent(mapview(@optic(_.x), ma)) === parent(ma) === a

    # multiple arrays - not implemented
    # ma = @inferred mapview((x, y) -> x + y, 1:3, [10, 20, 30])
    # @test ma == [11, 22, 33]
    # @test @inferred(ma[2]) == 22
    # @test @inferred(ma[CartesianIndex(2)]) == 22

    ma = @inferred mapview(-, [1 2 3; 4 5 6])
    @test ma == [-1 -2 -3; -4 -5 -6]
    @test ma[1, 2] == -2
    @test ma[CartesianIndex(1, 2)] == -2
    ma_s = @inferred ma[:, 2:3]
    @test ma_s::MappedArray == [-2 -3; -5 -6]
    @test parent(ma_s)::Matrix == [2 3; 5 6]
    ma_s = @inferred ma[1, :]
    @test ma_s::MappedArray == [-1, -2, -3]
    @test parent(ma_s)::Vector == [1, 2, 3]
    ma_s = @inferred ma[1, 2:3]
    @test ma_s::MappedArray == [-2, -3]
    @test parent(ma_s)::Vector == [2, 3]

    ma = @inferred mapview(x -> x + 1, view([10, 20, 30], 2:3))
    @test ma == [21, 31]

    a = [10, 20, 30]
    mav = view(mapview(x -> x + 1, a), 2:3)
    @test mav == [21, 31]

    ma = @inferred mapview((@o convert(Float64, _ + 1)), a)
    @test eltype(ma) == Float64
    @test ma == a .+ 1
    ma[2] = 50.
    @test a == [10, 49, 30]

    ma = mapview(x -> x + 1, [1, 2, 3])
    @test (@inferred map(x -> 2x, ma)) == [4, 6, 8]
    @test (@inferred map(abs ∘ -, ma)) == [2, 3, 4]
    @test (@inferred map(Float64, ma))::Vector{Float64} == [2, 3, 4]
    @test map(Any[x -> 2x][1], ma) == [4, 6, 8]
    @test map(Function[abs ∘ -][1], ma) == [2, 3, 4]
    @test (@inferred filter(>(2), ma)) == [3, 4]
    @test (@inferred filter(iseven ∘ abs, ma)) == [2, 4]
    @test filter(Any[>(2)][1], ma) == [3, 4]
    @test filter(Bool, mapview(x -> x > 1, [1, 2, 3])) == [true, true]

    # map on a large SVector only avoids allocating if inlined or specialized on f
    function summaps(f::F, vs) where {F}
        s = 0.0
        for v in vs
            s += sum(map(f, v))
        end
        s
    end
    svs = fill(mapview(x -> x + 1.0, SVector{64}(1.0:64.0)), 3)
    @test summaps(x -> 2x, svs) == 12864
    allocs(f::F, vs) where {F} = @allocated summaps(f, vs)
    allocs(abs, svs)
    @test allocs(abs, svs) == 0
end

@testitem "mapview - bulk setindex!" begin
    using Accessors
    using OffsetArrays, StructArrays
    using JLArrays: jl, JLArrays

    a = [1., 2, 3, 4]
    ma = mapview(exp10, a)
    ma[2:3] = [1e5, 1e6]
    @test a == [1, 5, 6, 4]
    ma[[4, 1]] = [1e7, 1e8]
    @test a == [8, 5, 6, 7]
    ma[[true, false, false, true]] = [1e1, 1e2]
    @test a == [1, 5, 6, 2]
    ma[:] = [1e1, 1e2, 1e3, 1e4]
    @test a == [1, 2, 3, 4]
    ma[2:3] = 1e9
    @test a == [1, 9, 9, 4]
    @test_throws DimensionMismatch ma[2:3] = [1., 2, 3]
    v = fill(100., 2)
    @test (@allocated ma[2:3] = v) < 100

    # aliased right-hand side
    a = [1., 2, 3, 4]
    ma = mapview(exp10, a)
    ma[2:4] = view(ma, 1:3)
    @test a == [1, 1, 2, 3]

    m = [1. 2; 3 4]
    mm = mapview(exp10, m)
    mm[1, :] = [1e5, 1e6]
    @test m == [5 6; 3 4]
    mm[[CartesianIndex(1, 1), CartesianIndex(2, 2)]] = [1e7, 1e8]
    @test m == [7 6; 3 8]

    nts = [(x=1, y=:a), (x=2, y=:b), (x=3, y=:c)]
    mapview(@optic(_.x), nts)[2:3] = [10, 20]
    @test nts == [(x=1, y=:a), (x=10, y=:b), (x=20, y=:c)]

    oa = OffsetArray([1., 2, 3], -1)
    mapview(exp10, oa)[0:1] = [1e5, 1e6]
    @test oa == OffsetArray([5., 6, 3], -1)

    sa = StructArray(x=[1., 2, 3], y=[:a, :b, :c])
    mapview(@optic(_.x * 2), sa)[2:3] = [10., 20.]
    @test sa.x == [1, 5, 10]

    # no scalar indexing of the parent
    ja = jl([1., 2, 3, 4])
    JLArrays.allowscalar(false)
    mapview(exp10, ja)[2:3] = [1e5, 1e6]
    @test Array(ja) == [1, 5, 6, 4]
end

@testitem "mapview - resizing" begin
    using Accessors

    a = [1., 2, 3]
    ma = mapview(exp10, a)
    @test pushfirst!(ma, 1e4) === ma
    @test a == [4, 1, 2, 3]
    @test prepend!(ma, [1e5, 1e6]) === ma
    @test a == [5, 6, 4, 1, 2, 3]
    @test insert!(ma, 2, 1e7) === ma
    @test a == [5, 7, 6, 4, 1, 2, 3]
    @test pop!(ma) == 1e3
    @test popfirst!(ma) == 1e5
    @test a == [7, 6, 4, 1, 2]
    @test deleteat!(ma, 2) === ma
    @test a == [7, 4, 1, 2]
    @test deleteat!(ma, [1, 3]) === ma
    @test a == [4, 2]
    @test resize!(ma, 1) === ma
    @test a == [4]
    @test length(resize!(ma, 3)) == 3
    @test empty!(ma) === ma
    @test isempty(a)
    @test sizehint!(ma, 10) === ma

    a = [1., 2, 3, 4, 5]
    ma = mapview(exp10, a)
    @test keepat!(ma, [1, 3, 5]) === ma
    @test a == [1, 3, 5]
    @test splice!(ma, 2) == 1e3
    @test a == [1, 5]
    @test splice!(ma, 1, [1e7, 1e8]) == 1e1
    @test a == [7, 8, 5]
    @test splice!(ma, 1:2) == [1e7, 1e8]
    @test a == [5]
    @test splice!(ma, 1:1, [1e1, 1e2]) == [1e5]
    @test a == [1, 2]

    # whole parent elements are removed, not just their mapped parts
    rows = [(x=i, y=Symbol('a' + i - 1)) for i in 1:5]
    mx = mapview(@optic(_.x), rows)
    @test filter!(isodd, mx) === mx
    @test rows == [(x=1, y=:a), (x=3, y=:c), (x=5, y=:e)]
    @test pop!(mx) == 5
    @test rows == [(x=1, y=:a), (x=3, y=:c)]
    @test_throws Exception push!(mx, 10)

    rows = [(x=1, y=:a), (x=2, y=:b), (x=1, y=:c), (x=-2, y=:d)]
    mx = mapview(@optic(_.x), rows)
    @test unique!(mx) === mx
    @test rows == [(x=1, y=:a), (x=2, y=:b), (x=-2, y=:d)]
    @test unique!(abs, mx) === mx
    @test rows == [(x=1, y=:a), (x=2, y=:b)]

    @test_throws MethodError pop!(mapview(exp10, [1. 2; 3 4]))
    @test_throws MethodError empty!(mapview(exp10, [1. 2; 3 4]))
end

@testitem "mapview - show" begin
    using Accessors

    a = [1., 2, 3]
    @test summary(mapview(exp10, a)) == "3-element mapview(exp10, ::Vector{Float64}) with eltype Float64"
    @test summary(mapview(sqrt ∘ abs, a)) == "3-element mapview(sqrt ∘ abs, ::Vector{Float64}) with eltype Float64"
    @test summary(mapview(@optic(_.x), [(x=1,)])) == "1-element mapview((@o _.x), ::Vector{@NamedTuple{x::Int64}}) with eltype Int64"
    @test summary(mapview(-, [1 2; 3 4])) == "2×2 mapview(-, ::Matrix{Int64}) with eltype Int64"
    @test summary(mapview(exp10, view(a, 2:3))) == "2-element mapview(exp10, view(::Vector{Float64}, 2:3)) with eltype Float64"
    @test summary(view(mapview(exp10, a), 2:3)) == "2-element view(mapview(exp10, ::Vector{Float64}), 2:3) with eltype Float64"
    @test occursin("mapview(exp10, ::Vector{Float64})", sprint(show, MIME"text/plain"(), mapview(exp10, a)))
end

@testitem "mapview - parentindices" begin
    using OffsetArrays

    @test parentindices(mapview(exp10, [1., 2, 3])) == (1:3,)
    @test parentindices(mapview(-, [1 2; 3 4])) == (1:2, 1:2)
    ma = mapview(-, OffsetArray([10, 20, 30], -1))
    @test parentindices(ma) == (0:2,)
    @test (-).(parent(ma)[parentindices(ma)...]) == ma
end

@testitem "mapview - aliasing" begin
    using FlexiMaps: MappedArray

    v = [1, 2, 3, 4]
    m = mapview(-, v)
    @test Base.mightalias(m, v)
    @test Base.mightalias(view(m, 2:3), v)
    @test !Base.mightalias(m, [1, 2, 3, 4])
    @test Base.dataids(m) == Base.dataids(v)
    @test Base.dataids(mapview(x -> x^2, 1:4)) == ()

    mc = Base.unaliascopy(m)
    @test mc::typeof(m) == [-1, -2, -3, -4]
    @test !Base.mightalias(mc, v)

    m .= view(v, 4:-1:1)
    @test v == [-4, -3, -2, -1]
    @test m == [4, 3, 2, 1]

    v = [1, 2, 3, 4]
    v .= view(mapview(-, v), 4:-1:1)
    @test v == [-4, -3, -2, -1]

    v = [1, 2, 3, 4]
    v .= mapview(-, v) .+ 10
    @test v == [9, 8, 7, 6]
end

@testitem "mapview - KeyedArray" begin
    using FlexiMaps: MappedArray
    using AxisKeys

    a = KeyedArray([1, 2, 3], a=[:a, :b, :c])
    ma = @inferred mapview(x -> x + 1, a)
    @test ma[2] == 3
    @test ma[a=2] == 3
    @test ma[a=Key([:b,:c])] == [3, 4]
    @test (@view ma[a=2:3]) == [3, 4]
    @test ma(:a) == 2
    @test ma(a=[:a, :c]) == [2, 4]
    
    @test axiskeys(ma) === axiskeys(a)
    @test axiskeys(ma, 1) === axiskeys(a, 1)
    @test dimnames(ma) === dimnames(a)
    @test dimnames(ma, 1) === dimnames(a, 1)

    mma = @inferred map(x -> x + 1, ma)
    @test mma::KeyedArray == KeyedArray([3, 4, 5], a=[:a, :b, :c])
    fma = @inferred filter(x -> x >= 3, ma)
    @test fma isa MappedArray
    @test collect(fma)::KeyedArray == KeyedArray([3, 4], a=[:b, :c])
end

@testitem "mapview - StructArrays" begin
    using Accessors
    using StructArrays

    sa = StructArray(x=[1, 2, 3], y=[:a, :b, :c])
    msa = @inferred mapview(@optic(_.x), sa)
    @test msa === sa.x
    @test mapview(@optic(_[:x]), sa) == sa.x
    @test mapview(@optic(_[2]), sa) === sa.y
    @test mapview(first, sa) === sa.x
    @test mapview(last, sa) === sa.y
    
    msa = mapview(@optic(_[(:y, :x)]), sa)
    @test msa == map(@optic(_[(:y, :x)]), sa)
    @test msa.x === sa.x
    msa[1] = (y=:d, x=10)
    @test sa == StructArray(x=[10, 2, 3], y=[:d, :b, :c])

    # property that isn't a column
    struct WithComputed
        x::Int
    end
    Base.getproperty(w::WithComputed, p::Symbol) = p === :doubled ? 2 * getfield(w, :x) : getfield(w, p)
    sa = StructArray([WithComputed(1), WithComputed(2)])
    @test mapview(@optic(_.x), sa) === StructArrays.components(sa).x
    @test (@inferred mapview(@optic(_.doubled), sa)) == [2, 4]
    @test mapview(@optic(_.doubled + 1), sa) == [3, 5]

    sa = StructArray([(1, 2), (3, 4)])
    @test mapview(Accessors.PropertyLens(2), sa) === StructArrays.components(sa)[2]
end

@testitem "mapview - Dictionaries" begin
    using Accessors
    using Dictionaries

    a = dictionary([:a => 1, :b => 2, :c => 3])
    ma = @inferred mapview(@optic(_ + 1), a)
    @test ma == dictionary([:a => 2, :b => 3, :c => 4])
    @test ma isa AbstractDictionary{Symbol, Int}
    @test @inferred(ma[:c]) == 4
    # ensure we get a view
    a[:b] = 20
    @test ma == dictionary([:a => 2, :b => 21, :c => 4])

    ma[:c] = 11
    @test a == dictionary([:a => 1, :b => 20, :c => 10])
    @test ma == dictionary([:a => 2, :b => 21, :c => 11])

    @test (@inferred mapview(identity, a)) == a
end

@testitem "mapview - iterators" begin
    a = [1, 2, 3]
    ma = @inferred mapview(x -> x + 1, (x for x in a))
    @test ma == [2, 3, 4]
    @test @inferred(eltype(ma)) == Int
    @test @inferred(first(ma)) == 2
    @test @inferred(collect(ma)) == [2, 3, 4]
    @test @inferred(findmax(ma)) == (4, 3)
    # ensure we get a view
    a[2] = 20
    @test ma == [2, 21, 4]
end

@testitem "mapview - callable is a type" begin
    using FlexiMaps: MappedArray, MappedAny

    struct P{T}
        x::T
    end

    ma = @inferred mapview(Complex, [1, 2])
    @test ma isa MappedArray{Complex{Int}, 1, Type{Complex}}
    @test (@inferred ma[1]) == 1 + 0im
    @test ma == [1 + 0im, 2 + 0im]

    mp = @inferred mapview(P, [1, 2])
    @test mp isa MappedArray{P{Int}, 1, Type{P}}
    @test (@inferred mp[1]) == P(1)
    @test mp == [P(1), P(2)]

    mg = mapview(Complex, (x for x in [1, 2, 3]))
    @test mg isa MappedAny{Type{Complex}}
    @test (@inferred eltype(mg)) == Complex{Int}
    @test collect(mg) == [1 + 0im, 2 + 0im, 3 + 0im]

    function sumiter(A)
        s = 0.0 + 0.0im
        for x in A
            s += x
        end
        s
    end
    function noalloc()
        mav = mapview(Complex, rand(10))
        sumiter(mav)  # warmup
        @allocated sumiter(mav)
    end
    @test noalloc() == 0
end

@testitem "mapview - ranges" begin
    using FlexiMaps: MappedArray
    using Accessors
    using Dates
    using Unitful

    rng = mapview(deg2rad, 0:90:360)::AbstractRange
    @test rng ≈ [0, π/2, π, 3π/2, 2π]
    @test collect(rng) ≈ [0, π/2, π, 3π/2, 2π]
    @test first(rng) ≈ 0
    @test last(rng) ≈ 2π
    @test step(rng) ≈ π/2
    @test !isempty(rng)

    rng = mapview(@optic(_ + 1), 0:10)::AbstractRange
    @test rng == 1:11
    @test step(rng) == 1

    rng = mapview(@optic((_ + 1) / 2), 0:10)::AbstractRange
    @test rng == 0.5:0.5:5.5
    @test step(rng) == 0.5

    rng = mapview(@optic(_ * u"m"), 0:10)::AbstractRange
    @test rng == (0:1:10)u"m"
    @test step(rng) === 1u"m"

    rng = mapview(ustrip, (0:10)u"m")::AbstractRange
    @test rng == 0:10
    @test step(rng) === 1

    rng = mapview((@o ustrip(u"cm", _)), (0:10)u"m")::AbstractRange
    @test rng == 0:100:1000
    @test step(rng) === 100

    rng = mapview((@o u"cm"(_)), (0:10)u"m")::AbstractRange
    @test rng == (0:100:1000)*u"cm"
    @test step(rng) === 100u"cm"

    rng = mapview((@o _ |> u"cm"), (0:10)u"m")::AbstractRange
    @test rng == (0:100:1000)*u"cm"
    @test step(rng) === 100u"cm"

    rng = mapview(x -> x + 1, 0:10)::MappedArray
    @test rng == map(x->x+1, 0:10)

    rng = mapview(@optic(_ ^ 2), 0:10)::MappedArray
    @test rng == map(x->x^2, 0:10)

    @test @inferred(mapview(@optic(_ + 1), 1:5))::AbstractRange == 2:6
    @test mapview(@optic(_ - 1), 1:5)::AbstractRange == 0:4
    @test mapview(Base.Fix1(-, 7), 1:5)::AbstractRange == 6:-1:2
    @test mapview(-, 1:5)::AbstractRange == -1:-1:-5
    @test mapview(+, 1:5)::AbstractRange == 1:5
    @test @inferred(mapview(@optic(_ * 2), 1:5))::AbstractRange == 2:2:10
    @test mapview(Base.Fix1(*, 2), 1:5)::AbstractRange == 2:2:10
    @test mapview(@optic(_ * 0), 1:3)::AbstractRange == [0, 0, 0]
    @test @inferred(mapview(@optic(_ / 2), 1:5))::AbstractRange == 0.5:0.5:2.5
    @test @inferred(mapview(@optic((_ + 1) / 2), 0:10))::AbstractRange == 0.5:0.5:5.5
    @test mapview(@optic(_ + 1), typemax(Int)-1:typemax(Int))::AbstractRange == [typemax(Int), typemin(Int)]

    @test @inferred(mapview(@optic(_ * 0.5), LinRange(0.0, 1.0, 5))) === LinRange(0.0, 0.5, 5)
    @test mapview(@optic((_ + 1) * 0.5), LinRange(0.0, 1.0, 5)) === LinRange(0.5, 1.0, 5)

    # step stays exact far from zero
    @test step(@inferred(mapview(deg2rad, 10^6:10^6+1000))) == deg2rad(1)
    @test step(mapview(rad2deg, 10^6:10^6+1000)) == rad2deg(1)
    @test step(@inferred(mapview(deg2rad ∘ Base.Fix2(*, 2), 10^6:10^6+1000))) == deg2rad(2)

    # non-numeric constants aren't necessarily evenly spaced
    rng = mapview(@optic(_ + Month(1)), Date(2020, 1, 29):Day(1):Date(2020, 2, 3))::MappedArray
    @test rng == Date.(2020, [2, 2, 2, 3, 3, 3], [29, 29, 29, 1, 2, 3])
    rng = mapview(@optic(_ + Day(1)), Date(2020, 1, 31):Month(1):Date(2020, 4, 30))::MappedArray
    @test rng == Date.(2020, [2, 3, 4, 5], [1, 1, 1, 1])
    rng = mapview(@optic(_ * "s"), 'a':'c')::MappedArray
    @test rng == ["as", "bs", "cs"]
end

@testitem "maprange" begin
    using Unitful
    using Accessors
    using IntervalSets

    let
        r = maprange(identity, 1, 10, length=5)
        @test r ≈ range(1, 10, length=5)
        @test_broken step(r) ≈ 2.25

        @test maprange(log10, 1, 10, length=5) === maprange(log10, 1..10; length=5)

        lr = @inferred maprange(log10, 0.1, 10, length=5)
        @test lr ≈ [0.1, √0.1, 1, √10, 10]
        @test maprange(log10, 0.1, 10, step=0.5) ≈ [0.1, √0.1, 1, √10, 10]

        @test maprange(log, 1, 1im, length=3) ≈ [1, √(0.5) + √(0.5)im, 1im]
        @test maprange(log, √0.5 * (-1-1im), √0.5 * (-1+1im), length=3) ≈ [√0.5 * (-1-1im), 1, √0.5 * (-1+1im)]

        for f in [log, log2, log10, @optic(log(0.1, _))]
            lr = @inferred maprange(f, 0.1, 10, length=5)
            @test lr ≈ [0.1, √0.1, 1, √10, 10]
            lr = @inferred maprange(f, 10, 0.1, length=5)
            @test lr ≈ [0.1, √0.1, 1, √10, 10] |> reverse
        end

        lr = @inferred maprange(@optic(log(ustrip(u"m", _))), 0.1u"m", 10u"m", length=5)
        @test lr ≈ [0.1, √0.1, 1, √10, 10]u"m"
        lr = @inferred maprange(@optic(log(ustrip(u"m", _))), 10u"cm", 10u"m", length=5)
        @test lr ≈ [0.1, √0.1, 1, √10, 10]u"m"
        lr = @inferred maprange(log ∘ ustrip, 10u"cm", 10u"m", length=5)
        @test lr ≈ [0.1, √0.1, 1, √10, 10]u"m"
        lr = @inferred maprange(@optic(log(_.a)), (a=0.1, b=5), (a=100., b=5), length=4)
        @test map(r->r.a, lr) ≈ [0.1, 1, 10, 100]
        @test map(r->r.b, lr) ≈ [5, 5, 5, 5]

        # @testset for a in [10], b in [100], len in [2:10; 12345]
        @testset for a in [1, 10, 100, 1000, 1e-10, 1e10], b in [1, 10, 100, 1000, 1e-10, 1e10], len in [2:10; 12345]
            rng = maprange(log, a, b, length=len)
            @test length(rng) == len
            a != b && @test allunique(rng)
            @test issorted(rng, rev=a > b)
            @test minimum(rng) == min(a, b)
            @test maximum(rng) == max(a, b)
            @test map(log, rng) ≈ range(log(a), log(b), length=len)

            rng = maprange(log, a, b, step=0.5)
            a != b && @test allunique(rng)
            @test issorted(rng, rev=a > b)
            @test map(log, rng) ≈ range(log(a), log(b), step=0.5)
        end
    end
end


@testitem "LogRange" begin
    # test from https://github.com/JuliaLang/julia/pull/39071
    const LogRange = (a, b, l) -> maprange(log, a, b, length=l)

    # basic idea
    @test LogRange(2, 16, 4) ≈ [2, 4, 8, 16]
    @test LogRange(1/8, 8.0, 7) ≈ [0.125, 0.25, 0.5, 1.0, 2.0, 4.0, 8.0]
    @test LogRange(1000, 1, 4) ≈ [1000, 100, 10, 1]
    @test LogRange(1, 10^9, 19)[1:2:end] ≈ 10 .^ (0:9)

    # negative & complex
    # @test LogRange(-1, -4, 3) == [-1, -2, -4]
    # @test LogRange(1, -1+0.0im, 3) == [1, im, -1]
    # @test LogRange(1, -1-0.0im, 3) == [1, -im, -1]

    # endpoints
    @test LogRange(0.1f0, 100, 33)[1] === 0.1f0
    @test LogRange(0.789, 123_456, 135_790)[[begin, end]] == [0.789, 123_456]
    @test LogRange(nextfloat(0f0), floatmax(Float32), typemax(Int))[end] === floatmax(Float32)
    @test LogRange(nextfloat(Float16(0)), floatmax(Float16), 66_000)[end] === floatmax(Float16)
    @test first(LogRange(pi, 2pi, 3000)) === LogRange(pi, 2pi, 3000)[1] === Float64(pi)
    @test last(LogRange(0.01, 0.1, 3000)) === 0.1
    # @test last(LogRange(-0.01, -0.1, 3000)) === last(LogRange(-0.01, -0.1, 3000))[end] === -0.1
    if Int == Int64
        @test LogRange(0.1, 1000, 2^54)[end] === 1000.0
        # @test LogRange(-0.1, -1000, 2^55)[end] === -1000.0
    end

    # empty, only, NaN, Inf
    # @test first(LogRange(1, 2, 0)) === 1.0
    # @test last(LogRange(1, 2, 0)) === 2.0
    # @test isnan(first(LogRange(0, 2, 0)))
    @test only(LogRange(2pi, 2pi, 1)) === LogRange(2pi, 2pi, 1)[1] === 2pi
    # @test isnan(LogRange(1, NaN, 3)[2])
    # @test isinf(LogRange(1, Inf, 3)[2])
    # @test isnan(LogRange(0, 2, 3)[1])

    # types
    @test eltype(LogRange(1, 10, 3)) == Float64
    @test eltype(LogRange(1, 10, Int32(3))) == Float64
    @test eltype(LogRange(1, 10f0, 3)) == Float32
    @test eltype(LogRange(1f0, 10, 3)) == Float32
    # @test eltype(LogRange(1f0, 10+im, 3)) == ComplexF32
    # @test eltype(LogRange(1f0, 10.0+im, 3)) == ComplexF64
    @test eltype(LogRange(1, big(10), 3)) == BigFloat
    @test LogRange(big"0.3", big(pi), 50)[1] == big"0.3"
    @test LogRange(big"0.3", big(pi), 50)[end] == big(pi)

    # errors
    @test_throws ArgumentError LogRange(1, 10, -1)
    @test_throws ArgumentError LogRange(1, 10, 1) # endpoints must differ
    @test_throws DomainError LogRange(1, -1, 3)   # needs complex numbers
    @test_throws ArgumentError LogRange(1, 10, 2)[true]
    @test_throws BoundsError LogRange(1, 10, 2)[3]

    # # printing
    # @test repr(LogRange(1,2,3)) == "LogRange(1.0, 2.0, 3)"
    # @test repr("text/plain", LogRange(1,2,3)) == "3-element LogRange{Float64}:\n 1.0, 1.41421, 2.0"
end

@testitem "map-accessors" begin
    using StructArrays
    using Accessors

    xs = [(a=1, b=2), (a=3, b=4)]
    @test @inferred(mapset(a=x -> x.b^2, xs)) == [(a=4, b=2), (a=16, b=4)]
    @test @inferred(mapset(a=x -> x.b^2, b=x -> x.a, xs)) == [(a=4, b=1), (a=16, b=3)]
    @test @inferred(mapinsert(c=x -> x.b^2, xs)) == [(a=1, b=2, c=4), (a=3, b=4, c=16)]
    @test @inferred(mapinsert(c=x -> x.b^2, d=x -> x.a + x.b, xs)) == [(a=1, b=2, c=4, d=3), (a=3, b=4, c=16, d=7)]

    @test mapinsert⁻(c=@optic(_.b^2), xs) == [(a=1, c=4), (a=3, c=16)]
    @test mapinsert⁻(c=@optic(_.b^2), d=@optic(_.b), xs) == [(a=1, c=4, d=2), (a=3, c=16, d=4)]

    @test @inferred(mapsetview(a=x -> x.b^2, xs)) == [(a=4, b=2), (a=16, b=4)]
    @test @inferred(mapsetview(a=x -> x.b^2, b=x -> x.a, xs)) == [(a=4, b=1), (a=16, b=3)]
    @test @inferred(mapinsertview(c=x -> x.b^2, xs)) == [(a=1, b=2, c=4), (a=3, b=4, c=16)]
    @test @inferred(mapinsertview(c=x -> x.b^2, d=x -> x.a + x.b, xs)) == [(a=1, b=2, c=4, d=3), (a=3, b=4, c=16, d=7)]

    sa = StructArray(xs)
    sm = @inferred(mapset(a=x -> x.b^2, sa))
    @test sm.a == [4, 16]
    @test sm.b === sa.b
    sm = @inferred(mapinsert(c=x -> x.b^2, sa))
    @test sm.b === sa.b
    @test sm.c == [4, 16]
    sm = @inferred mapinsert⁻(c=@optic(_.b^2), sa)
    @test sm.a === sa.a
    @test sm.c == [4, 16]
    @test sm[1] == (a=1, c=4)
end

@testitem "_" begin
    import Aqua
    Aqua.test_all(FlexiMaps; ambiguities=false, piracies=(; treat_as_own=[SubArray]))
    Aqua.test_ambiguities(FlexiMaps)

    import CompatHelperLocal as CHL
    CHL.@check()
end
