set_version("1.2.7")

-- Termux/Android: xmake may resolve system fmt/spdlog/abseil whose include
-- dir is $PREFIX/include. Added as `-isystem`, that dir shadows libc++'s
-- C wrappers (<string.h>, <math.h>, ...). Treat external package headers as
-- normal `-I` so the compiler keeps its own libc++ search order.
if os.getenv("PREFIX") then
    set_policy("package.include_external_headers", false)
end
set_languages("c++20")

-- MSVC has no gcov runtime, so only add the coverage mode where it can work.
if is_plat("windows") then
    add_rules("mode.debug", "mode.release")
else
    add_rules("mode.debug", "mode.release", "mode.coverage")
end

add_requires("fmt", "spdlog", "nlohmann_json", "doctest", "nanobench")
add_requires("microsoft-gsl", {alias = "ms-gsl"})
add_requires("cxxopts", {system = false})

option("tests")
    set_default(true)
    set_showmenu(true)
    set_description("Build the doctest suite")
option_end()

option("benchmarks")
    set_default(false)
    set_showmenu(true)
    set_description("Build the nanobench micro-benchmarks")
option_end()

option("standalone")
    set_default(true)
    set_showmenu(true)
    set_description("Build the standalone example")
option_end()

-- Coverage is gcov-based (GCC/Clang). MSVC has no gcov runtime, so warn instead
-- of silently pretending the build is instrumented.
if is_mode("coverage") and is_plat("windows") then
    print("warning: coverage mode requires GCC/Clang (gcov); MSVC builds will not be instrumented")
end

add_includedirs("include", "../py2cpp/include", "../xnetwork-cpp/include",
                "../mywheel-cpp/include", "../netlistx-cpp/include")

-- xmake 3.x exposes set_rundir() in target scope only; benchmarks/tests read
-- fixtures via ../../testcases, so keep the historic rundir on runnable targets.
local function set_default_rundir()
    if is_plat("linux") then
        set_rundir("./build/linux/")
    elseif is_plat("windows") then
        set_rundir("./build/windows/")
    elseif is_plat("macosx") then
        set_rundir("./build/macosx/")
    end
end

local toolchain = get_config("toolchain")
local is_msvc_like = (toolchain == nil) or (toolchain == "msvc") or (toolchain == "clang-cl") or (toolchain == "clang_cl")

if is_plat("linux") then
    set_warnings("all", "error")
    -- Termux/Android ships its libc++ headers under $PREFIX
    local prefix = os.getenv("PREFIX")
    if prefix then
        add_cxflags("-Wno-unused-command-line-argument", {force = true})
        add_sysincludedirs(prefix .. "/include/c++/v1", {public = true})
    end
elseif is_plat("windows") and is_msvc_like then
    add_cxflags("/EHsc /W4 /WX /openmp /wd4702 /wd4996", {force = true})
elseif is_plat("windows") then
    add_cxflags("-Wall", "-Wextra", {force = true})
end

if is_mode("profile") then
    set_optimize("fastest")
    set_symbols("debug")
    if not is_msvc_like then
        add_cxflags("-pg", "-fno-omit-frame-pointer", {force = true})
        add_ldflags("-pg", {force = true})
    end
end

target("CkPttn")
    set_kind("static")
    add_files("source/*.cpp", "source/midlevel/*.cpp",
              "../netlistx-cpp/source/netlist_algo.cpp",
              "../netlistx-cpp/source/readwrite.cpp",
              "../netlistx-cpp/source/reader.cpp")
    add_packages("ms-gsl", "spdlog", "nlohmann_json")
    add_headerfiles("include/(ckpttn/**.hpp)", "include/(*.hpp)")
    add_includedirs("include", {public = true})
    add_rules("utils.install.cmake_importfiles")

if has_config("tests") then
    target("test_ckpttn")
        add_deps("CkPttn")
        add_files("test/source/*.cpp")
        add_packages("fmt", "doctest", "spdlog", "ms-gsl")
        add_tests("default")
        set_default_rundir()
end

if has_config("standalone") then
    target("ckpttn")
        add_deps("CkPttn")
        add_files("standalone/source/*.cpp")
        add_packages("cxxopts", "ms-gsl", "spdlog", "nlohmann_json")
        set_default_rundir()
end

-- bench_<target> = bench/<file>, same deps; nanobench only where used
if has_config("benchmarks") then
    local benches = {
        {"bench_fmbi_2pin_nets", "FMBi_2pin_nets.cpp", true},
        {"bench_fmbi_p1", "FMBi_p1.cpp", true},
        {"bench_fmkway_2pin_nets", "FMKWay_2pin_nets.cpp", true},
        {"bench_fmnn", "BenchFMNN.cpp", false},
        {"bench_ibm01", "BM_ibm01.cpp", true},
        {"bench_ibm18_stress", "BM_ibm18_stress.cpp", true},
        {"bench_param_sweep", "ParamSweep.cpp", false},
        {"bench_minhash_probe", "MinhashProbe.cpp", false},
    }
    for _, b in ipairs(benches) do
        target(b[1])
            add_deps("CkPttn")
            add_files("bench/" .. b[2])
            add_packages("ms-gsl", "spdlog", "nlohmann_json")
            set_default_rundir()
            if b[3] then
                add_packages("nanobench")
            end
    end
end
