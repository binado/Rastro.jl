"""
    RastroError(message)

Error for invalid input, configuration, or InferenceData.

[`julia_main`](@ref) prints `message` and returns the exit status `1`.
"""
struct RastroError <: Exception
    message::String
end

Base.showerror(io::IO, err::RastroError) = print(io, "RastroError: ", err.message)
