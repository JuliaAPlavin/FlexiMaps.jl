struct MappedArray{T, N, F, TX <: AbstractArray{<:Any, N}} <: AbstractArray{T, N}
    f::F
    parent::TX
end
MappedArray{T, N}(f, X) where {T, N} = MappedArray{T, N, Core.Typeof(f), typeof(X)}(f, X)
MappedArray{T}(f, X::AbstractArray{<:Any, N}) where {T, N} = MappedArray{T, N, Core.Typeof(f), typeof(X)}(f, X)
Accessors.constructorof(::Type{<:MappedArray}) = mapview
parent_type(::Type{<:MappedArray{T, N, F, TX}}) where {T, N, F, TX} = TX

Base.@propagate_inbounds Base.getindex(A::MappedArray, I...) = _getindex(A, to_indices(A, I))
Base.@propagate_inbounds _getindex(A::MappedArray, I::Tuple{Vararg{Integer}}) = _f(A)(parent(A)[I...])
Base.@propagate_inbounds _getindex(A::MappedArray, I::Tuple) = @set parent(A) = parent(A)[I...]

Base.@propagate_inbounds Base.setindex!(A::MappedArray, v, I...) = _setindex!(A, v, to_indices(A, I))
Base.@propagate_inbounds _setindex!(A::MappedArray, v, I::Tuple{Vararg{Integer}}) = (parent(A)[I...] = set(parent(A)[I...], _f(A), v); A)
Base.@propagate_inbounds _setindex!(A::MappedArray, v, I::Tuple) = (pv = view(parent(A), I...); pv .= set.(pv, Ref(_f(A)), v); A)

Base.push!(A::MappedArray, v) = (push!(parent(A), inverse(_f(A))(v)); A)
Base.append!(A::MappedArray, iter) = (append!(parent(A), map(inverse(_f(A)), iter)); A)
Base.pushfirst!(A::MappedArray, v) = (pushfirst!(parent(A), inverse(_f(A))(v)); A)
Base.prepend!(A::MappedArray, iter) = (prepend!(parent(A), map(inverse(_f(A)), iter)); A)
Base.insert!(A::MappedArray, i::Integer, v) = (insert!(parent(A), i, inverse(_f(A))(v)); A)

# structural changes always go to the parent: Base fallbacks would move values through setindex! instead
for fn in (:empty!, :resize!, :sizehint!, :deleteat!, :keepat!)
    @eval Base.$fn(A::MappedArray{<:Any, 1}, args...; kwargs...) = ($fn(parent(A), args...; kwargs...); A)
end
Base.pop!(A::MappedArray) = _f(A)(pop!(parent(A)))
Base.popfirst!(A::MappedArray) = _f(A)(popfirst!(parent(A)))
Base.filter!(pred, A::MappedArray{<:Any, 1}) = (filter!(pred ∘ _f(A), parent(A)); A)
Base.unique!(A::MappedArray{<:Any, 1}) = (unique!(_f(A), parent(A)); A)
Base.unique!(g, A::MappedArray{<:Any, 1}) = (unique!(g ∘ _f(A), parent(A)); A)
Base.splice!(A::MappedArray, i::Integer) = _f(A)(splice!(parent(A), i))
Base.splice!(A::MappedArray, i::Integer, ins) = _f(A)(splice!(parent(A), i, map(inverse(_f(A)), ins)))
Base.splice!(A::MappedArray, r::AbstractVector) = mapview(_f(A), splice!(parent(A), r))
Base.splice!(A::MappedArray, r::AbstractVector, ins) = mapview(_f(A), splice!(parent(A), r, map(inverse(_f(A)), ins)))

Base.dataids(A::MappedArray) = Base.dataids(parent(A))
Base.parentindices(A::MappedArray) = axes(parent(A))

function Base.showarg(io::IO, A::MappedArray, toplevel)
    print(io, "mapview(")
    show(io, _f(A))
    print(io, ", ")
    Base.showarg(io, parent(A), false)
    print(io, ")")
    toplevel && print(io, " with eltype ", eltype(A))
end
Base.unaliascopy(A::MappedArray) = typeof(A)(_f(A), Base.unaliascopy(parent(A)))


struct MappedAny{F, TX}
    f::F
    parent::TX
    MappedAny{F, TX}(f, X) where {F, TX} = new{F, TX}(f, X)
    MappedAny(f, X) = new{Core.Typeof(f), typeof(X)}(f, X)
end
parent_type(::Type{MappedAny{F, TX}}) where {F, TX} = TX

Base.@propagate_inbounds Base.getindex(A::MappedAny, I...) = _f(A)(parent(A)[I...])
Base.@propagate_inbounds Base.setindex!(A::MappedAny, v, I...) = (parent(A)[I...] = set(parent(A)[I...], _f(A), v); A)

Base.eltype(A::MappedAny) = Core.Compiler.return_type(_f(A), Tuple{_eltype(parent(A))})

@inline function Base.iterate(A::MappedAny, state...)
	it = iterate(parent(A), state...)
	isnothing(it) ?
        nothing :
        (_f(A)(first(it)), last(it))
end


const _MTT = Union{MappedArray, MappedAny}
@inline Base.parent(A::_MTT) = getfield(A, :parent)
@inline _f(A::_MTT) = getfield(A, :f)
Base.size(A::_MTT) = size(parent(A))
Base.length(A::_MTT) = length(parent(A))
Base.IndexStyle(::Type{MT}) where {MT <: _MTT} = IndexStyle(parent_type(MT))
Base.IteratorSize(::Type{MT}) where {MT <: _MTT} = Base.IteratorSize(parent_type(MT))
Base.IteratorEltype(::Type{MT}) where {MT <: _MTT} = Base.IteratorEltype(parent_type(MT))
Base.axes(A::_MTT) = axes(parent(A))
Base.keys(A::_MTT) = keys(parent(A))
Base.values(A::_MTT) = mapview(_f(A), values(parent(A)))
Base.keytype(A::_MTT) = keytype(parent(A))
Base.valtype(A::_MTT) = eltype(A)
Base.reverse(A::_MTT; kwargs...) = mapview(_f(A), reverse(parent(A); kwargs...))

@inline Base.map(f::F, A::_MTT) where {F} = map(f ∘ _f(A), parent(A))
@inline Base.collect(A::_MTT) = map(_f(A), parent(A))
Base.filter(f::F, A::_MTT) where {F} = @modify(parent(A)) do P
    filter(f ∘ _f(A), P)
end

Accessors.set(A::_MTT, ::typeof(parent), val) = constructorof(typeof(A))(_f(A), val)

for type in (
        :Dims,
        # mimic OffsetArrays signature
        :(Tuple{Union{Integer, AbstractUnitRange}, Vararg{Union{Integer, AbstractUnitRange}}}),
        # disambiguation with Base
        :(Tuple{Union{Integer, Base.OneTo}, Vararg{Union{Integer, Base.OneTo}}}),
        # Julia 1.13+ adds AbstractOneTo methods alongside the OneTo ones
        isdefined(Base, :AbstractOneTo) ?
            :(Tuple{Union{Integer, Base.AbstractOneTo}, Vararg{Union{Integer, Base.AbstractOneTo}}}) :
            :(Tuple{Integer, Vararg{Integer}}),
    )
    @eval Base.similar(::Type{MT}, dims::$(type)) where {MT <: _MTT} = similar(similar(parent_type(MT), dims), eltype(MT))
    @eval Base.similar(A::_MTT, T::Type, dims::$(type)) = similar(parent(A), T, dims)
end


Base.:(==)(A::AbstractArray, B::MappedAny) = B == A
function Base.:(==)(A::MappedAny, B::Union{AbstractArray, MappedAny})
    if axes(A) != axes(B)
        return false
    end
    anymissing = false
    for (a, b) in zip(A, B)
        eq = (a == b)
        if ismissing(eq)
            anymissing = true
        elseif !eq
            return false
        end
    end
    return anymissing ? missing : true
end

"""    mapview(f, X)

Like `map(f, X)` but doesn't materialize the result and returns a view.

Works on arrays, `Dictionaries.jl` dictionaries, and arbitrary iterables. Passes `length`, `keys` and others directly to the parent. Does its best to determine the resulting `eltype` without evaluating `f`. Supports both getting and setting values (through `Accessors.jl`).

For a range and `f` known to be affine, returns a regular range instead of a view.
"""
mapview(f::F, X::AbstractArray{T, N}) where {F, T, N} = MappedArray{Core.Compiler.return_type(f, Tuple{T}), N}(f, X)
mapview(f::F, X::AbstractRange{T}) where {F, T} = isaffine(f) ? _mapview_range(f, X) : @invoke mapview(f, X::AbstractVector{T})
mapview(f, X) = MappedAny(f, X)
mapview(f, X::_MTT) = mapview(f ∘ _f(X), parent(X))

for AT in (Any, AbstractArray, AbstractRange, _MTT)
    # remember to add the corresponding methods to DictionariesExt for disambiguation
    @eval mapview(p::typeof(identity), A::$AT) = A
end

islinear(f) = false
islinear(f::Union{typeof.((deg2rad, rad2deg, -, +))...}) = true
islinear(f::Base.Fix1{<:Union{typeof.((*,))...}, <:Number}) = true
islinear(f::Base.Fix2{<:Union{typeof.((*, /))...}, <:Number}) = true
islinear(f::ComposedFunction) = islinear(f.inner) && islinear(f.outer)

isaffine(f) = islinear(f)
isaffine(f::Base.Fix1{<:Union{typeof.((-, +))...}, <:Number}) = true
isaffine(f::Base.Fix2{<:Union{typeof.((-, +))...}, <:Number}) = true
isaffine(f::ComposedFunction) = isaffine(f.inner) && isaffine(f.outer)

_mapview_range(f, X) = StepRangeLen(f(first(X)), islinear(f) ? f(step(X)) : f(first(X) + step(X)) - f(first(X)), length(X))
_mapview_range(f, X::LinRange) = LinRange(f(first(X)), f(last(X)), length(X))


"""
    maprange(f, start; stop, length)
    maprange(f; start, stop, length)
    maprange(f, start, stop; length)

`length` values between `start` and `stop`, so that `f(x)` is incremented in uniform steps. Uses `mapview` in order not to materialize the array.

`maprange(identity, ...)` is equivalent to `range(...)`. Most common application - log-spaced ranges:

`maprange(log, 10, 1000, length=5) ≈ [10, 31.6227766, 100, 316.227766, 1000]`

Other transformations can also be useful:

`maprange(sqrt, 16, 1024, length=5) == [16, 121, 324, 625, 1024]`
"""
function maprange end

maprange(f; start, stop, length=nothing, step=nothing) = maprange(f, start, stop, length; step)
maprange(f, start; stop, length=nothing, step=nothing) = maprange(f, start, stop, length; step)
maprange(f, start, stop; length=nothing, step=nothing) = maprange(f, start, stop, length; step)
maprange(f, start, stop, length; step=nothing) = maprange(f, promote(start, stop)..., length; step)
function maprange(f, start::T, stop::T, length; step=nothing) where {T}
    isnothing(length) == isnothing(step) && throw(ArgumentError("Exactly one, length or step, should be specified"))
    if inverse(f) isa NoInverse
        @assert set(start, f, f(start)) == set(stop, f, f(start))
        @assert set(start, f, f(stop)) == set(stop, f, f(stop))
    end
    rng = range(f(start), f(stop); length, step)
    if applicable(isless, start, stop)
        lo, hi = minmax(start, stop)
        mapview(rng) do x
            # if f is always invertible:
            # fx = inverse(f)(x)
            fx = set(lo, f, x)
            x === first(rng) && return oftype(fx, start)
            !isnothing(length) && x === last(rng) && return oftype(fx, stop)
            clamp(fx, lo, hi)
        end
    else
        mapview(rng) do x
            fx = set(start, f, x)
            x === first(rng) && return oftype(fx, start)
            !isnothing(length) && x === last(rng) && return oftype(fx, stop)
            fx
        end
    end
end
