cmake_minimum_required(VERSION 3.24)

set(CMAKE_TOOLCHAIN_FILE
    ${CMAKE_CURRENT_SOURCE_DIR}/vcpkg/scripts/buildsystems/vcpkg.cmake
    CACHE STRING "Vcpkg toolchain file")

# sdl3's upstream vcpkg port fails to build on systems whose glibc declares
# getresuid/getresgid under _GNU_SOURCE (e.g. current Arch): SDL's CMake
# HAVE_GETRESUID/HAVE_GETRESGID checks don't define _GNU_SOURCE, so they miss
# the declaration that SDL_internal.h's own _GNU_SOURCE define exposes in the
# real translation unit, and its static fallback then conflicts with it. This
# overlay patches the check to match.
set(VCPKG_OVERLAY_PORTS
    ${CMAKE_CURRENT_SOURCE_DIR}/cmake/vcpkg-overlay-ports
    CACHE STRING "Vcpkg overlay ports")

project(wowless LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

include(CheckCCompilerFlag)
check_c_compiler_flag(-ffast-math HAVE_FFAST_MATH)
if(HAVE_FFAST_MATH)
  add_compile_options(-ffast-math)
  # elune's floating point classification and math library must be compiled
  # without fast-math: with it, the Ubuntu and Windows Ninja CI builds computed
  # math.round(125, -1) as 120 instead of 130.
  set_source_files_properties(elune/liblua/llimits.c elune/liblua/lmathlib.c
                              PROPERTIES COMPILE_OPTIONS -fno-fast-math)
endif()

include(CheckCXXCompilerFlag)
check_cxx_compiler_flag(-fno-exceptions HAVE_FNO_EXCEPTIONS)
check_cxx_compiler_flag(/EH- HAVE_EH_MINUS)
if(HAVE_FNO_EXCEPTIONS)
  add_compile_options($<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions>)
elseif(HAVE_EH_MINUS)
  add_compile_options($<$<COMPILE_LANGUAGE:CXX>:/EH->)
endif()

if(NOT BUILD_SHARED_LIBS)
  set(CMAKE_C_VISIBILITY_PRESET hidden)
  set(CMAKE_CXX_VISIBILITY_PRESET hidden)
  set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)
endif()

set(elune_SOURCE_DIR elune)
set(elune_BINARY_DIR ${CMAKE_BINARY_DIR}/_deps/elune-build)
add_library(
  elune
  ${elune_SOURCE_DIR}/liblua/lapi.c
  ${elune_SOURCE_DIR}/liblua/lapi.c
  ${elune_SOURCE_DIR}/liblua/lauxlib.c
  ${elune_SOURCE_DIR}/liblua/lbaselib.c
  ${elune_SOURCE_DIR}/liblua/lbitlib.c
  ${elune_SOURCE_DIR}/liblua/lcode.c
  ${elune_SOURCE_DIR}/liblua/lcorolib.c
  ${elune_SOURCE_DIR}/liblua/ldblib.c
  ${elune_SOURCE_DIR}/liblua/ldebug.c
  ${elune_SOURCE_DIR}/liblua/ldo.c
  ${elune_SOURCE_DIR}/liblua/ldump.c
  ${elune_SOURCE_DIR}/liblua/lfunc.c
  ${elune_SOURCE_DIR}/liblua/lgc.c
  ${elune_SOURCE_DIR}/liblua/linit.c
  ${elune_SOURCE_DIR}/liblua/liolib.c
  ${elune_SOURCE_DIR}/liblua/llex.c
  ${elune_SOURCE_DIR}/liblua/llimits.c
  ${elune_SOURCE_DIR}/liblua/lmanip.c
  ${elune_SOURCE_DIR}/liblua/lmathlib.c
  ${elune_SOURCE_DIR}/liblua/lmem.c
  ${elune_SOURCE_DIR}/liblua/loadlib.c
  ${elune_SOURCE_DIR}/liblua/lobject.c
  ${elune_SOURCE_DIR}/liblua/lopcodes.c
  ${elune_SOURCE_DIR}/liblua/loslib.c
  ${elune_SOURCE_DIR}/liblua/lparser.c
  ${elune_SOURCE_DIR}/liblua/lreadline.c
  ${elune_SOURCE_DIR}/liblua/lsec.c
  ${elune_SOURCE_DIR}/liblua/lseclib.c
  ${elune_SOURCE_DIR}/liblua/lstate.c
  ${elune_SOURCE_DIR}/liblua/lstatslib.c
  ${elune_SOURCE_DIR}/liblua/lstring.c
  ${elune_SOURCE_DIR}/liblua/lstrlib.c
  ${elune_SOURCE_DIR}/liblua/ltable.c
  ${elune_SOURCE_DIR}/liblua/ltablib.c
  ${elune_SOURCE_DIR}/liblua/ltm.c
  ${elune_SOURCE_DIR}/liblua/lundump.c
  ${elune_SOURCE_DIR}/liblua/lvm.c
  ${elune_SOURCE_DIR}/liblua/lzio.c)
block()
set(LUA_CPATH_ESCAPED "")
set(LUA_DISABLE_LOADLIB ON)
set(LUA_PATH_ESCAPED "")
set(LUAI_BITSINT 32)
if(CMAKE_SYSTEM_NAME STREQUAL "Darwin")
  set(LUA_DIRSEP_ESCAPED "/")
  set(LUA_USE_LINUX OFF)
  set(LUA_USE_MACOS ON)
  set(LUA_USE_POSIX ON)
  set(LUA_USE_WINDOWS OFF)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  set(LUA_DIRSEP_ESCAPED "/")
  set(LUA_USE_LINUX ON)
  set(LUA_USE_MACOS OFF)
  set(LUA_USE_POSIX ON)
  set(LUA_USE_WINDOWS OFF)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Windows")
  set(LUA_DIRSEP_ESCAPED "\\\\")
  set(LUA_USE_LINUX OFF)
  set(LUA_USE_MACOS OFF)
  set(LUA_USE_POSIX OFF)
  set(LUA_USE_WINDOWS ON)
else()
  message(FATAL_ERROR "unsupported platform")
endif()
set(LUA_USE_UTF8_CASE ON)
configure_file(${elune_SOURCE_DIR}/liblua/include/luaconf.h.in
               ${elune_BINARY_DIR}/luaconf.h)
endblock()
find_path(UTF8H_INCLUDE_DIRS utf8h/utf8.h)
target_include_directories(elune PRIVATE ${UTF8H_INCLUDE_DIRS}/utf8h)
target_include_directories(elune PUBLIC ${elune_SOURCE_DIR}/liblua/include
                                        ${elune_BINARY_DIR})
target_link_libraries(elune PRIVATE $<$<PLATFORM_ID:Darwin,Linux>:m>
                                    $<$<PLATFORM_ID:Windows>:bcrypt>)
target_compile_definitions(elune
                           PRIVATE $<$<PLATFORM_ID:Darwin,Linux>:_GNU_SOURCE>)
set_target_properties(elune PROPERTIES C_STANDARD 11)

add_executable(bootstraplua ${elune_SOURCE_DIR}/lua/lua.c)
target_link_libraries(bootstraplua PRIVATE elune)

find_package(expat CONFIG REQUIRED)

function(lua2c name)
  foreach(arg ${ARGN})
    string(FIND ${arg} "=" eqpos)
    math(EXPR eqposy "${eqpos} + 1")
    string(SUBSTRING ${arg} 0 ${eqpos} package)
    string(SUBSTRING ${arg} ${eqposy} -1 file)
    if(${file} STREQUAL "p")
      list(APPEND preloads ${package})
    elseif(NOT (${file} STREQUAL "c"))
      string(REPLACE "." "_" pkg ${package})
      set(output lua2c/${pkg}.c)
      set(cmd ${CMAKE_CURRENT_SOURCE_DIR}/tools/file2c.lua)
      if(IS_ABSOLUTE "${file}")
        file(RELATIVE_PATH displayfile ${CMAKE_SOURCE_DIR} "${file}")
      else()
        set(displayfile "${file}")
      endif()
      add_custom_command(
        OUTPUT ${output}
        COMMAND bootstraplua ${cmd} ${package} ${file} ${output} ${displayfile}
        DEPENDS ${cmd} ${file})
      list(APPEND deps ${output})
    endif()
  endforeach()
  add_custom_command(
    OUTPUT ${name}.c
    COMMAND bootstraplua ${CMAKE_CURRENT_SOURCE_DIR}/tools/lua2c.lua ${name}
            ${ARGN}
    DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/tools/lua2c.lua ${deps})
  add_library(${name} ${name}.c tools/file2c.h tools/lua2c.h ${deps})
  target_include_directories(${name} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
  target_link_libraries(${name} PRIVATE elune ${preloads})
endfunction()

set(luaexpat_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/luaexpat)
lua2c(luaexpat lxp=c)
target_sources(luaexpat PRIVATE ${luaexpat_SOURCE_DIR}/src/lxplib.c)
target_link_libraries(luaexpat PRIVATE expat::expat)

find_package(yaml CONFIG REQUIRED)

find_package(ZLIB REQUIRED)

find_package(unofficial-sqlite3 CONFIG REQUIRED)

lua2c(wowlesssqlite wowless.sqlite=c)
target_sources(wowlesssqlite PRIVATE wowless/sqlite.c)
target_link_libraries(wowlesssqlite PRIVATE unofficial::sqlite3::sqlite3)

set(luafilesystem_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/luafilesystem)
lua2c(luafilesystem lfs=c)
target_sources(luafilesystem PRIVATE ${luafilesystem_SOURCE_DIR}/src/lfs.c)

set(say_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/say)
lua2c(say say=${say_SOURCE_DIR}/src/say/init.lua)

set(luassert_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/luassert)
lua2c(
  luassert
  luassert=${luassert_SOURCE_DIR}/src/init.lua
  luassert.array=${luassert_SOURCE_DIR}/src/array.lua
  luassert.assert=${luassert_SOURCE_DIR}/src/assert.lua
  luassert.assertions=${luassert_SOURCE_DIR}/src/assertions.lua
  luassert.compatibility=${luassert_SOURCE_DIR}/src/compatibility.lua
  luassert.formatters=${luassert_SOURCE_DIR}/src/formatters/init.lua
  luassert.formatters.binarystring=${luassert_SOURCE_DIR}/src/formatters/binarystring.lua
  luassert.languages.ar=${luassert_SOURCE_DIR}/src/languages/ar.lua
  luassert.languages.de=${luassert_SOURCE_DIR}/src/languages/de.lua
  luassert.languages.en=${luassert_SOURCE_DIR}/src/languages/en.lua
  luassert.languages.fr=${luassert_SOURCE_DIR}/src/languages/fr.lua
  luassert.languages.is=${luassert_SOURCE_DIR}/src/languages/is.lua
  luassert.languages.ja=${luassert_SOURCE_DIR}/src/languages/ja.lua
  luassert.languages.ko=${luassert_SOURCE_DIR}/src/languages/ko.lua
  luassert.languages.nl=${luassert_SOURCE_DIR}/src/languages/nl.lua
  luassert.languages.ru=${luassert_SOURCE_DIR}/src/languages/ru.lua
  luassert.languages.ua=${luassert_SOURCE_DIR}/src/languages/ua.lua
  luassert.languages.zh=${luassert_SOURCE_DIR}/src/languages/zh.lua
  luassert.match=${luassert_SOURCE_DIR}/src/match.lua
  luassert.matchers=${luassert_SOURCE_DIR}/src/matchers/init.lua
  luassert.matchers.composite=${luassert_SOURCE_DIR}/src/matchers/composite.lua
  luassert.matchers.core=${luassert_SOURCE_DIR}/src/matchers/core.lua
  luassert.mock=${luassert_SOURCE_DIR}/src/mock.lua
  luassert.modifiers=${luassert_SOURCE_DIR}/src/modifiers.lua
  luassert.namespaces=${luassert_SOURCE_DIR}/src/namespaces.lua
  luassert.spy=${luassert_SOURCE_DIR}/src/spy.lua
  luassert.state=${luassert_SOURCE_DIR}/src/state.lua
  luassert.stub=${luassert_SOURCE_DIR}/src/stub.lua
  luassert.util=${luassert_SOURCE_DIR}/src/util.lua
  say=p)

set(argparse_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/argparse)
lua2c(argparse argparse=${argparse_SOURCE_DIR}/src/argparse.lua)

set(date_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/date)
lua2c(date date=${date_SOURCE_DIR}/src/date.lua)

set(tsort_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/tsort)
lua2c(tsort resty.tsort=${tsort_SOURCE_DIR}/lib/resty/tsort.lua)

set(minheap_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/minheap)
lua2c(minheap minheap=${minheap_SOURCE_DIR}/minheap.lua)

set(luapath_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/luapath)
lua2c(
  luapath
  path=${luapath_SOURCE_DIR}/lua/path.lua
  path.fs=${luapath_SOURCE_DIR}/lua/path/fs.lua
  path.findfile=${luapath_SOURCE_DIR}/lua/path/findfile.lua
  path.lfs.fs=${luapath_SOURCE_DIR}/lua/path/lfs/fs.lua
  path.syscall.fs=${luapath_SOURCE_DIR}/lua/path/syscall/fs.lua
  path.lfs.impl.fs=${luapath_SOURCE_DIR}/lua/path/lfs/impl/fs.lua
  path.module=${luapath_SOURCE_DIR}/lua/path/module.lua
  path.win32.alien.fs=${luapath_SOURCE_DIR}/lua/path/win32/alien/fs.lua
  path.win32.alien.types=${luapath_SOURCE_DIR}/lua/path/win32/alien/types.lua
  path.win32.alien.utils=${luapath_SOURCE_DIR}/lua/path/win32/alien/utils.lua
  path.win32.alien.wcs=${luapath_SOURCE_DIR}/lua/path/win32/alien/wcs.lua
  path.win32.ffi.fs=${luapath_SOURCE_DIR}/lua/path/win32/ffi/fs.lua
  path.win32.ffi.types=${luapath_SOURCE_DIR}/lua/path/win32/ffi/types.lua
  path.win32.ffi.wcs=${luapath_SOURCE_DIR}/lua/path/win32/ffi/wcs.lua
  path.win32.fs=${luapath_SOURCE_DIR}/lua/path/win32/fs.lua
  path.win32.wcs=${luapath_SOURCE_DIR}/lua/path/win32/wcs.lua)

set(penlight_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/penlight)
lua2c(
  penlight
  luafilesystem=p
  pl=${penlight_SOURCE_DIR}/lua/pl/init.lua
  pl.app=${penlight_SOURCE_DIR}/lua/pl/app.lua
  pl.array2d=${penlight_SOURCE_DIR}/lua/pl/array2d.lua
  pl.class=${penlight_SOURCE_DIR}/lua/pl/class.lua
  pl.compat=${penlight_SOURCE_DIR}/lua/pl/compat.lua
  pl.comprehension=${penlight_SOURCE_DIR}/lua/pl/comprehension.lua
  pl.config=${penlight_SOURCE_DIR}/lua/pl/config.lua
  pl.data=${penlight_SOURCE_DIR}/lua/pl/data.lua
  pl.Date=${penlight_SOURCE_DIR}/lua/pl/Date.lua
  pl.dir=${penlight_SOURCE_DIR}/lua/pl/dir.lua
  pl.file=${penlight_SOURCE_DIR}/lua/pl/file.lua
  pl.func=${penlight_SOURCE_DIR}/lua/pl/func.lua
  pl.import_into=${penlight_SOURCE_DIR}/lua/pl/import_into.lua
  pl.input=${penlight_SOURCE_DIR}/lua/pl/input.lua
  pl.lapp=${penlight_SOURCE_DIR}/lua/pl/lapp.lua
  pl.lexer=${penlight_SOURCE_DIR}/lua/pl/lexer.lua
  pl.List=${penlight_SOURCE_DIR}/lua/pl/List.lua
  pl.luabalanced=${penlight_SOURCE_DIR}/lua/pl/luabalanced.lua
  pl.Map=${penlight_SOURCE_DIR}/lua/pl/Map.lua
  pl.MultiMap=${penlight_SOURCE_DIR}/lua/pl/MultiMap.lua
  pl.operator=${penlight_SOURCE_DIR}/lua/pl/operator.lua
  pl.OrderedMap=${penlight_SOURCE_DIR}/lua/pl/OrderedMap.lua
  pl.path=${penlight_SOURCE_DIR}/lua/pl/path.lua
  pl.permute=${penlight_SOURCE_DIR}/lua/pl/permute.lua
  pl.pretty=${penlight_SOURCE_DIR}/lua/pl/pretty.lua
  pl.seq=${penlight_SOURCE_DIR}/lua/pl/seq.lua
  pl.Set=${penlight_SOURCE_DIR}/lua/pl/Set.lua
  pl.sip=${penlight_SOURCE_DIR}/lua/pl/sip.lua
  pl.strict=${penlight_SOURCE_DIR}/lua/pl/strict.lua
  pl.stringio=${penlight_SOURCE_DIR}/lua/pl/stringio.lua
  pl.stringx=${penlight_SOURCE_DIR}/lua/pl/stringx.lua
  pl.tablex=${penlight_SOURCE_DIR}/lua/pl/tablex.lua
  pl.template=${penlight_SOURCE_DIR}/lua/pl/template.lua
  pl.test=${penlight_SOURCE_DIR}/lua/pl/test.lua
  pl.text=${penlight_SOURCE_DIR}/lua/pl/text.lua
  pl.types=${penlight_SOURCE_DIR}/lua/pl/types.lua
  pl.url=${penlight_SOURCE_DIR}/lua/pl/url.lua
  pl.utils=${penlight_SOURCE_DIR}/lua/pl/utils.lua
  pl.xml=${penlight_SOURCE_DIR}/lua/pl/xml.lua)

set(vstruct_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/vstruct)
lua2c(
  vstruct
  vstruct.api=${vstruct_SOURCE_DIR}/api.lua
  vstruct.ast=${vstruct_SOURCE_DIR}/ast.lua
  vstruct.ast.Bitpack=${vstruct_SOURCE_DIR}/ast/Bitpack.lua
  vstruct.ast.IO=${vstruct_SOURCE_DIR}/ast/IO.lua
  vstruct.ast.List=${vstruct_SOURCE_DIR}/ast/List.lua
  vstruct.ast.Name=${vstruct_SOURCE_DIR}/ast/Name.lua
  vstruct.ast.Node=${vstruct_SOURCE_DIR}/ast/Node.lua
  vstruct.ast.Number=${vstruct_SOURCE_DIR}/ast/Number.lua
  vstruct.ast.Repeat=${vstruct_SOURCE_DIR}/ast/Repeat.lua
  vstruct.ast.Root=${vstruct_SOURCE_DIR}/ast/Root.lua
  vstruct.ast.Table=${vstruct_SOURCE_DIR}/ast/Table.lua
  vstruct.compat1x=${vstruct_SOURCE_DIR}/compat1x.lua
  vstruct.cursor=${vstruct_SOURCE_DIR}/cursor.lua
  vstruct.frexp=${vstruct_SOURCE_DIR}/frexp.lua
  vstruct=${vstruct_SOURCE_DIR}/init.lua
  vstruct.io=${vstruct_SOURCE_DIR}/io.lua
  vstruct.io.a=${vstruct_SOURCE_DIR}/io/a.lua
  vstruct.io.b=${vstruct_SOURCE_DIR}/io/b.lua
  vstruct.io.bigendian=${vstruct_SOURCE_DIR}/io/bigendian.lua
  vstruct.io.c=${vstruct_SOURCE_DIR}/io/c.lua
  vstruct.io.defaults=${vstruct_SOURCE_DIR}/io/defaults.lua
  vstruct.io.endianness=${vstruct_SOURCE_DIR}/io/endianness.lua
  vstruct.io.f=${vstruct_SOURCE_DIR}/io/f.lua
  vstruct.io.hostendian=${vstruct_SOURCE_DIR}/io/hostendian.lua
  vstruct.io.i=${vstruct_SOURCE_DIR}/io/i.lua
  vstruct.io.littleendian=${vstruct_SOURCE_DIR}/io/littleendian.lua
  vstruct.io.m=${vstruct_SOURCE_DIR}/io/m.lua
  vstruct.io.p=${vstruct_SOURCE_DIR}/io/p.lua
  vstruct.io.s=${vstruct_SOURCE_DIR}/io/s.lua
  vstruct.io.seekb=${vstruct_SOURCE_DIR}/io/seekb.lua
  vstruct.io.seekf=${vstruct_SOURCE_DIR}/io/seekf.lua
  vstruct.io.seekto=${vstruct_SOURCE_DIR}/io/seekto.lua
  vstruct.io.u=${vstruct_SOURCE_DIR}/io/u.lua
  vstruct.io.x=${vstruct_SOURCE_DIR}/io/x.lua
  vstruct.io.z=${vstruct_SOURCE_DIR}/io/z.lua
  vstruct.lexer=${vstruct_SOURCE_DIR}/lexer.lua)

add_library(luamain tools/luamain.c tools/luamain.h tools/lua2c.h
                    tools/file2c.h)
target_include_directories(luamain PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(luamain PUBLIC elune)

function(add_lua_executable name main)
  file(RELATIVE_PATH main_displayfile ${CMAKE_SOURCE_DIR} "${main}")
  add_custom_command(
    OUTPUT ${name}luafile.c
    COMMAND bootstraplua ${CMAKE_CURRENT_SOURCE_DIR}/tools/file2c.lua main
            ${main} ${name}luafile.c ${main_displayfile}
    DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/tools/file2c.lua ${main})
  set(luamain ${name}luamain.c)
  add_custom_command(
    OUTPUT ${luamain}
    COMMAND bootstraplua ${CMAKE_CURRENT_SOURCE_DIR}/tools/luamain.lua
            ${luamain} ${ARGN}
    DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/tools/luamain.lua ${main})
  add_executable(${name} ${luamain} ${name}luafile.c)
  target_include_directories(${name} PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
  target_link_libraries(${name} PRIVATE ${ARGN} luamain)
endfunction()

lua2c(wowlessyaml wowapi.cyaml=c
      wowapi.yaml=${CMAKE_CURRENT_SOURCE_DIR}/wowapi/yaml.lua)
target_sources(wowlessyaml PRIVATE wowapi/cyaml.c)
target_link_libraries(wowlessyaml PRIVATE yaml)

add_lua_executable(yaml2lua ${CMAKE_CURRENT_SOURCE_DIR}/tools/yaml2lua.lua
                   penlight toolsutil wowlessyaml)
add_lua_executable(lua2yaml ${CMAKE_CURRENT_SOURCE_DIR}/tools/lua2yaml.lua
                   penlight wowlessyaml)

function(yaml2lua basename)
  set(input ${CMAKE_CURRENT_SOURCE_DIR}/data/${basename}.yaml)
  set(output runtime/${basename}.lua)
  add_custom_command(
    OUTPUT ${output}
    COMMAND yaml2lua ${input} ${output}
    DEPENDS yaml2lua ${input})
endfunction()

yaml2lua(datafiles)
yaml2lua(modules)
yaml2lua(products)

lua2c(toolsprettywrite
      tools.prettywrite=${CMAKE_CURRENT_SOURCE_DIR}/tools/prettywrite.lua)
lua2c(toolsutil tools.util=${CMAKE_CURRENT_SOURCE_DIR}/tools/util.lua
      toolsprettywrite=p)

add_lua_executable(sqls ${CMAKE_CURRENT_SOURCE_DIR}/tools/sqls.lua penlight
                   toolsutil wowlessyaml)
add_custom_command(
  COMMENT "Collecting SQL"
  OUTPUT stamp/sqls.txt
  BYPRODUCTS runtime/sqls.yaml
  COMMAND sqls ${CMAKE_CURRENT_BINARY_DIR}/generated/sqls.yaml
  COMMAND
    ${CMAKE_COMMAND} -E copy_if_different
    ${CMAKE_CURRENT_BINARY_DIR}/generated/sqls.yaml
    ${CMAKE_CURRENT_BINARY_DIR}/runtime/sqls.yaml
  COMMAND ${CMAKE_COMMAND} -E touch ${CMAKE_CURRENT_BINARY_DIR}/stamp/sqls.txt
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPFILE generated/sqls.yaml.d
  DEPENDS sqls data/sql.yaml)
add_custom_target(stamp_sqls DEPENDS stamp/sqls.txt)

lua2c(wowlessutil luapath=p wowless.mixin=c
      wowless.util=${CMAKE_CURRENT_SOURCE_DIR}/wowless/util.lua)
target_sources(wowlessutil PRIVATE wowless/mixin.c)

lua2c(wowlessxmlutil
      wowless.xmlutil=${CMAKE_CURRENT_SOURCE_DIR}/wowless/xmlutil.lua)

set(cjson_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/cjson)
lua2c(luacjson cjson=c)
target_sources(
  luacjson PRIVATE ${cjson_SOURCE_DIR}/fpconv.c ${cjson_SOURCE_DIR}/lua_cjson.c
                   ${cjson_SOURCE_DIR}/strbuf.c)

add_lua_executable(listfile ${CMAKE_CURRENT_SOURCE_DIR}/tools/listfile.lua
                   argparse luacjson penlight toolsutil)

file(MAKE_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/generated
     ${CMAKE_CURRENT_BINARY_DIR}/lua2c ${CMAKE_CURRENT_BINARY_DIR}/runtime
     ${CMAKE_CURRENT_BINARY_DIR}/stamp)

add_custom_command(
  OUTPUT stamp/listfile.txt
  BYPRODUCTS runtime/listfile.lua
  COMMAND listfile ${CMAKE_CURRENT_SOURCE_DIR}/vendor/dbdefs/manifest.json
          generated/listfile.lua
  COMMAND ${CMAKE_COMMAND} -E copy_if_different generated/listfile.lua
          runtime/listfile.lua
  COMMAND ${CMAKE_COMMAND} -E touch stamp/listfile.txt
  DEPENDS listfile ${CMAKE_CURRENT_SOURCE_DIR}/vendor/dbdefs/manifest.json)
add_custom_target(listfilelua DEPENDS stamp/listfile.txt)
lua2c(runtimelistfile runtime.listfile=runtime/listfile.lua)
add_dependencies(runtimelistfile listfilelua)

set_property(
  DIRECTORY
  APPEND
  PROPERTY CMAKE_CONFIGURE_DEPENDS
           ${CMAKE_CURRENT_SOURCE_DIR}/data/products.yaml)
file(STRINGS ${CMAKE_CURRENT_SOURCE_DIR}/data/products.yaml products_yaml)
foreach(line ${products_yaml})
  if(line MATCHES "^- (.+)$")
    list(APPEND products ${CMAKE_MATCH_1})
  endif()
endforeach()

add_lua_executable(
  dblist
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/dblist.lua
  argparse
  penlight
  toolsutil
  wowlesssqlite
  wowlessyaml)

foreach(product ${products})
  set(f ${product}_dblist.lua)
  add_custom_command(
    OUTPUT stamp/${f}
    BYPRODUCTS runtime/${f}
    COMMAND dblist ${product}
    COMMAND ${CMAKE_COMMAND} -E copy_if_different generated/${f} runtime/${f}
    COMMAND ${CMAKE_COMMAND} -E touch stamp/${f}
    DEPENDS dblist runtime/sqls.yaml runtime/${product}.lua)
  add_custom_target(stamp_${product}_dblist DEPENDS stamp/${f})
  add_dependencies(stamp_${product}_dblist datalua_${product}_lua stamp_sqls)
endforeach()

set(lpeg_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/lpeg)
lua2c(lpeg lpeg=c)
target_sources(
  lpeg
  PRIVATE ${lpeg_SOURCE_DIR}/lpcap.c ${lpeg_SOURCE_DIR}/lpcode.c
          ${lpeg_SOURCE_DIR}/lpcset.c ${lpeg_SOURCE_DIR}/lpprint.c
          ${lpeg_SOURCE_DIR}/lptree.c ${lpeg_SOURCE_DIR}/lpvm.c)

set(luadbd_SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/vendor/luadbd)
lua2c(luadbd luadbd.parser=${luadbd_SOURCE_DIR}/luadbd/parser.lua)

add_lua_executable(
  dbdefs
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/dbdefs.lua
  argparse
  lpeg
  luadbd
  penlight
  toolsutil)

foreach(product ${products})
  if(CMAKE_GENERATOR MATCHES "Ninja")
    set(dblist_dep runtime/${product}_dblist.lua)
  else()
    set(dblist_dep stamp/${product}_dblist.lua)
  endif()
  set(f ${product}_dbdefs.lua)
  add_custom_command(
    OUTPUT stamp/${f}
    BYPRODUCTS runtime/${f}
    COMMAND dbdefs ${product} ${CMAKE_CURRENT_SOURCE_DIR}
    COMMAND ${CMAKE_COMMAND} -E copy_if_different generated/${f} runtime/${f}
    COMMAND ${CMAKE_COMMAND} -E touch stamp/${f}
    DEPFILE generated/${f}.d
    DEPENDS dbdefs ${dblist_dep} runtime/products/${product}/build.lua)
  add_custom_target(stamp_${product}_dbdefs DEPENDS stamp/${f})
  add_dependencies(stamp_${product}_dbdefs stamp_${product}_dblist)
endforeach()

lua2c(toolsenum tools.enum=${CMAKE_CURRENT_SOURCE_DIR}/tools/enum.lua)
lua2c(toolsxmlcontainment
      tools.xmlcontainment=${CMAKE_CURRENT_SOURCE_DIR}/tools/xmlcontainment.lua)

add_lua_executable(
  prep
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/prep.lua
  argparse
  penlight
  toolsenum
  toolsutil
  wowlessutil
  wowlessxmlutil
  wowlessyaml)

foreach(product ${products})
  add_custom_command(
    OUTPUT stamp/${product}.txt
    BYPRODUCTS runtime/${product}.lua generated/${product}_stubs.cpp
    COMMAND
      prep ${product} --sqls ${CMAKE_CURRENT_BINARY_DIR}/runtime/sqls.yaml
      --output ${CMAKE_CURRENT_BINARY_DIR}/generated/${product}.lua --coutput
      ${CMAKE_CURRENT_BINARY_DIR}/generated/${product}_stubs.cpp
    COMMAND
      ${CMAKE_COMMAND} -E copy_if_different
      ${CMAKE_CURRENT_BINARY_DIR}/generated/${product}.lua
      ${CMAKE_CURRENT_BINARY_DIR}/runtime/${product}.lua
    COMMAND ${CMAKE_COMMAND} -E touch
            ${CMAKE_CURRENT_BINARY_DIR}/stamp/${product}.txt
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    DEPFILE generated/${product}.lua.d
    DEPENDS prep runtime/sqls.yaml)
  add_custom_target(datalua_${product}_lua DEPENDS stamp/${product}.txt)
  add_dependencies(datalua_${product}_lua stamp_sqls)
  lua2c(datalua_${product}
        build.products.${product}.data=runtime/${product}.lua
        build.products.${product}.stubs=c)
  target_sources(
    datalua_${product}
    PRIVATE ${CMAKE_CURRENT_BINARY_DIR}/generated/${product}_stubs.cpp)
  if(MSVC)
    target_compile_options(datalua_${product} PRIVATE /Gy-)
  endif()
  add_dependencies(datalua_${product} datalua_${product}_lua)
  list(APPEND dataluas datalua_${product})
endforeach()

lua2c(toolssqlite3ext tools.sqlite3ext=c)
target_sources(toolssqlite3ext PRIVATE tools/sqlite3ext.c)
target_link_libraries(toolssqlite3ext PRIVATE unofficial::sqlite3::sqlite3)

add_lua_executable(
  sqlite
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/sqlite.lua
  argparse
  penlight
  toolsdb2
  toolssqlite3ext
  wowlesssqlite)

foreach(product ${products})
  if(CMAKE_GENERATOR MATCHES "Ninja")
    set(dblist_dep runtime/${product}_dblist.lua)
    set(dbdefs_dep runtime/${product}_dbdefs.lua)
  else()
    set(dblist_dep stamp/${product}_dblist.lua)
    set(dbdefs_dep stamp/${product}_dbdefs.lua)
  endif()
  add_custom_command(
    OUTPUT ${product}_schema.sqlite3
    COMMAND sqlite ${product}
    DEPENDS sqlite ${dbdefs_dep} ${dblist_dep})
  list(APPEND schemadbs ${product}_schema.sqlite3)
  add_custom_command(
    OUTPUT ${product}_data.sqlite3
    COMMAND sqlite -f ${product}
    DEPENDS sqlite ${dbdefs_dep} ${dblist_dep} ${product}_fetch.txt)
endforeach()

find_package(CURL REQUIRED)
find_package(OpenSSL REQUIRED)

add_library(tactless vendor/tactless/tactless.c vendor/tactless/tactless.h)
target_include_directories(tactless PUBLIC vendor/tactless)
target_link_libraries(tactless PRIVATE OpenSSL::Crypto CURL::libcurl ZLIB::ZLIB)

lua2c(toolstactless tactless=c)
target_sources(toolstactless PRIVATE tools/tactless.c)
target_link_libraries(toolstactless PRIVATE tactless)

find_package(CascLib CONFIG REQUIRED)
lua2c(toolscasclib tools.casclib=c)
target_sources(toolscasclib
               PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/tools/casclib.cpp)
if(TARGET CascLib::casc_static)
  target_link_libraries(toolscasclib PRIVATE CascLib::casc_static)
else()
  target_link_libraries(toolscasclib PRIVATE CascLib::casc)
endif()
add_lua_executable(casc ${CMAKE_CURRENT_SOURCE_DIR}/tools/casc.lua toolscasclib)

lua2c(wowlesstoc wowless.toc=${CMAKE_CURRENT_SOURCE_DIR}/wowless/toc.lua)

add_lua_executable(
  fetch
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/fetch.lua
  argparse
  luaexpat
  luapath
  penlight
  runtimelistfile
  toolsdb2
  toolstactless
  toolsutil
  wowlesstoc)

foreach(product ${products})
  if(CMAKE_GENERATOR MATCHES "Ninja")
    set(dblist_dep runtime/${product}_dblist.lua)
  else()
    set(dblist_dep stamp/${product}_dblist.lua)
  endif()
  set(out ${product}_fetch.txt)
  add_custom_command(
    OUTPUT ${out}
    COMMAND fetch ${product}
    COMMAND ${CMAKE_COMMAND} -E touch ${out}
    DEPENDS fetch ${dblist_dep} runtime/products/${product}/build.lua
            runtime/products/${product}/config.lua)
endforeach()

lua2c(wowlessblp vstruct=p
      wowless.blp=${CMAKE_CURRENT_SOURCE_DIR}/wowless/blp.lua)

lua2c(wowlessrender
      wowless.render=${CMAKE_CURRENT_SOURCE_DIR}/wowless/render.lua)

add_lua_executable(
  gentest
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/gentest.lua
  argparse
  penlight
  toolsenum
  toolsutil
  toolsxmlcontainment
  wowlessxmlutil
  wowlessyaml)

# A generated WowlessBatchN LoadOnDemand addon is capacity for one gentest.lua
# warning batch (see warningBatchSize/warningBatchItems there); this is the one
# place that declares how many of them exist. gentest.lua fails the build if a
# real item list ever needs more batches than this provides, so raising it here
# is always safe.
set(warningbatchcount 4)

# gentoc reads every product's build.yaml (interface versions) and config.yaml
# (toc record).
set(builddeps)
foreach(product ${products})
  list(APPEND builddeps data/products/${product}/build.yaml
       data/products/${product}/config.yaml)
endforeach()

foreach(product ${products})
  set(d ${CMAKE_CURRENT_BINARY_DIR}/products/${product}/WowlessData)
  set(staging ${CMAKE_CURRENT_BINARY_DIR}/products/${product}/gentest-staging)
  file(MAKE_DIRECTORY ${d} ${staging})
  set(outs)
  macro(gentestto destdir file name)
    set(staged ${staging}/${file})
    set(out ${destdir}/${file})
    list(APPEND outs ${out})
    add_custom_command(
      OUTPUT ${staged}
      COMMAND gentest ${product} ${name} ${staged} ${ARGN}
      WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
      DEPFILE ${staged}.d
      DEPENDS gentest)
    add_custom_command(
      OUTPUT ${out}
      COMMAND ${CMAKE_COMMAND} -DSRC=${staged} -DDST_DIR=${destdir} -P
              ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
      DEPENDS ${staged})
  endmacro()
  macro(gentest file name)
    gentestto(${d} ${file} ${name})
  endmacro()
  gentest(WowlessData.toc toc)
  gentest(build.lua build)
  gentest(config.lua config)
  gentest(containment.lua containment)
  gentest(cvars.lua cvars)
  gentest(events.lua events)
  gentest(expectedgametypes.lua expectedgametypes)
  gentest(GameTypesComboAllowAllExclusions.lua allowAllExclusions)
  gentest(GameTypesComboAllowAllExclusionsPlusNonsense.lua
          allowAllExclusionsPlusNonsense)
  gentest(GameTypesComboAllowAllKnown.lua allowAllKnown)
  gentest(GameTypesComboExcludeAllExclusions.lua excludeAllExclusions)
  gentest(GameTypesComboExcludeAllExclusionsPlusNonsense.lua
          excludeAllExclusionsPlusNonsense)
  gentest(GameTypesComboExcludeAllKnown.lua excludeAllKnown)
  gentest(globalapis.lua globalapis)
  gentest(globals.lua globals)
  gentest(impltests.lua impltests)
  gentest(luaobjects.lua luaobjects)
  gentest(namespaceapis.lua namespaceapis)
  gentest(product.lua product)
  gentest(scripttypes.lua scripttypes)
  gentest(templates.lua templates)
  gentest(templates.xml templatexml)
  gentest(uiobjectapis.lua uiobjectapis)
  gentest(warningbatchsize.lua warningbatchsize)
  gentest(xml.lua xml)
  foreach(i RANGE 1 ${warningbatchcount})
    set(bd ${CMAKE_CURRENT_BINARY_DIR}/products/${product}/WowlessBatch${i})
    file(MAKE_DIRECTORY ${bd})
    gentestto(${bd} WowlessBatch${i}.toc warningbatchtoc --batch=${i}
              --batchcount=${warningbatchcount})
    gentestto(${bd} WowlessBatch${i}.xml warningbatchxml --batch=${i}
              --batchcount=${warningbatchcount})
  endforeach()
  set(out ${CMAKE_CURRENT_BINARY_DIR}/products/${product}/toctests.txt)
  list(APPEND outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND gentoc ${out} --product ${product} --toctests
            ${CMAKE_CURRENT_BINARY_DIR}/products/${product}
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    DEPENDS gentoc data/products.yaml ${builddeps})
  add_custom_command(
    OUTPUT ${product}_addon.txt
    COMMAND ${CMAKE_COMMAND} -E touch ${product}_addon.txt
    DEPENDS ${outs})
  list(APPEND addons ${product}_addon.txt)
endforeach()
add_custom_command(
  OUTPUT addons.txt
  COMMAND ${CMAKE_COMMAND} -E touch addons.txt
  DEPENDS ${addons})

lua2c(runtimeproducts runtime.products=runtime/products.lua)

add_lua_executable(
  bump
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/bump.lua
  argparse
  penlight
  runtimeproducts
  toolstactless
  wowlessyaml)
foreach(product ${products})
  add_custom_target(
    bump-${product}
    COMMAND bump ${product}
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})
endforeach()
add_custom_target(
  bump-all
  COMMAND bump
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})

add_lua_executable(
  gentoc
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/gentoc.lua
  argparse
  luapath
  penlight
  runtimeproducts
  wowlessyaml)

yaml2lua(impl)
yaml2lua(sql)
yaml2lua(test)
yaml2lua(uiobjectimpl)

foreach(product ${products})
  foreach(
    yaml
    apis
    build
    config
    cvars
    docs
    enums
    events
    globals
    luaobjects
    scripttypes
    stringenums
    structures
    uiobjects
    xml)
    yaml2lua(products/${product}/${yaml})
    list(
      APPEND
      yamlluas
      build.data.products.${product}.${yaml}=runtime/products/${product}/${yaml}.lua
    )
  endforeach()
endforeach()
list(
  APPEND
  schemas
  apis
  build
  config
  cvars
  datafiles
  docs
  doctable
  enums
  events
  function
  globals
  impl
  luaobjects
  modules
  products
  record
  schema
  schematype
  scripttypes
  sql
  stringenums
  structures
  test
  type
  uiobjectimpl
  uiobjects
  xml)
foreach(schema ${schemas})
  yaml2lua(schemas/${schema})
  list(APPEND yamlluas
       build.data.schemas.${schema}=runtime/schemas/${schema}.lua)
endforeach()

lua2c(
  wowapischema
  build.data.datafiles=runtime/datafiles.lua
  build.data.impl=runtime/impl.lua
  build.data.modules=runtime/modules.lua
  build.data.products=runtime/products.lua
  build.data.sql=runtime/sql.lua
  build.data.test=runtime/test.lua
  build.data.uiobjectimpl=runtime/uiobjectimpl.lua
  ${yamlluas}
  luapath=p
  wowapi.data=${CMAKE_CURRENT_SOURCE_DIR}/wowapi/data.lua
  wowapi.schema=${CMAKE_CURRENT_SOURCE_DIR}/wowapi/schema.lua)

lua2c(toolstedit tools.tedit=${CMAKE_CURRENT_SOURCE_DIR}/tools/tedit.lua)

add_lua_executable(
  docs
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/docs.lua
  argparse
  luaexpat
  penlight
  toolstedit
  toolsutil
  tsort
  wowapischema
  wowlessyaml)
foreach(product ${products})
  add_custom_target(
    docs-${product}
    COMMAND docs ${product}
    DEPENDS ${product}
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})
  list(APPEND docsallcmds COMMAND docs ${product})
endforeach()
add_custom_target(
  docs-all
  ${docsallcmds}
  DEPENDS ${products}
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})

add_lua_executable(autodocs ${CMAKE_CURRENT_SOURCE_DIR}/tools/autodocs.lua
                   argparse penlight runtimeproducts wowlessyaml)

add_lua_executable(errsv ${CMAKE_CURRENT_SOURCE_DIR}/tools/errsv.lua penlight
                   wowlessyaml)

lua2c(toolsdb2 tools.db2=${CMAKE_CURRENT_SOURCE_DIR}/tools/db2.lua vstruct=p)

add_lua_executable(db2dump ${CMAKE_CURRENT_SOURCE_DIR}/tools/db2dump.lua
                   argparse penlight toolsdb2)

add_lua_executable(rewrite ${CMAKE_CURRENT_SOURCE_DIR}/tools/rewrite.lua
                   argparse penlight wowlessyaml)

add_lua_executable(schema ${CMAKE_CURRENT_SOURCE_DIR}/tools/schema.lua argparse
                   penlight wowapischema wowlessyaml)

add_lua_executable(yedit ${CMAKE_CURRENT_SOURCE_DIR}/tools/yedit.lua argparse
                   penlight toolstedit wowlessyaml)

file(
  GENERATE
  OUTPUT runtime/platform.lua
  CONTENT
    "\
return '\
$<$<PLATFORM_ID:Darwin>:mac>\
$<$<PLATFORM_ID:Linux>:linux>\
$<$<PLATFORM_ID:Windows>:windows>\
'\n")

lua2c(
  wowlesslib
  luapath=p
  runtime.modules=runtime/modules.lua
  runtime.platform=runtime/platform.lua
  wowless.bubblewrap=c
  wowless.env=${CMAKE_CURRENT_SOURCE_DIR}/wowless/env.lua
  wowless.ext=c
  wowless.hlist=${CMAKE_CURRENT_SOURCE_DIR}/wowless/hlist.lua
  wowless.modules=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules.lua
  wowless.modules.addons=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/addons.lua
  wowless.modules.api=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/api.lua
  wowless.modules.atlas=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/atlas.lua
  wowless.modules.bindings=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/bindings.lua
  wowless.modules.calendar=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/calendar.lua
  wowless.modules.cgencode=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/cgencode.lua
  wowless.modules.clog=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/clog.lua
  wowless.modules.cstubs=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/cstubs.lua
  wowless.modules.cvars=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/cvars.lua
  wowless.modules.datetime=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/datetime.lua
  wowless.modules.dirty=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/dirty.lua
  wowless.modules.encodingutil=c
  wowless.modules.env=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/env.lua
  wowless.modules.errorhandler=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/errorhandler.lua
  wowless.modules.errors=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/errors.lua
  wowless.modules.eventqueue=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/eventqueue.lua
  wowless.modules.events=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/events.lua
  wowless.modules.fontinstance=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/fontinstance.lua
  wowless.modules.funtainer=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/funtainer.lua
  wowless.modules.gencode=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/gencode.lua
  wowless.modules.imports=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/imports.lua
  wowless.modules.intrinsics=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/intrinsics.lua
  wowless.modules.loader=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/loader.lua
  wowless.modules.luaobjects=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/luaobjects.lua
  wowless.modules.macrotext=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/macrotext.lua
  wowless.modules.mainloop=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/mainloop.lua
  wowless.modules.parentkey=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/parentkey.lua
  wowless.modules.platform=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/platform.lua
  wowless.modules.points=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/points.lua
  wowless.modules.region=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/region.lua
  wowless.modules.scripterrorqueue=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/scripterrorqueue.lua
  wowless.modules.scripts=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/scripts.lua
  wowless.modules.security=c
  wowless.modules.sqlitedb=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/sqlitedb.lua
  wowless.modules.sqls=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/sqls.lua
  wowless.modules.statusbar=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/statusbar.lua
  wowless.modules.system=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/system.lua
  wowless.modules.talents=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/talents.lua
  wowless.modules.templates=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/templates.lua
  wowless.modules.time=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/time.lua
  wowless.modules.uiobjectloader=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/uiobjectloader.lua
  wowless.modules.uiobjects=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/uiobjects.lua
  wowless.modules.uiobjecttypes=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/uiobjecttypes.lua
  wowless.modules.units=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/units.lua
  wowless.modules.vfs=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/vfs.lua
  wowless.modules.visibility=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/visibility.lua
  wowless.modules.warningqueue=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/warningqueue.lua
  wowless.modules.xml=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/xml.lua
  wowless.modules.xmleval=${CMAKE_CURRENT_SOURCE_DIR}/wowless/modules/xmleval.lua
  wowless.profiler=${CMAKE_CURRENT_SOURCE_DIR}/wowless/profiler.lua
  wowless.runner=${CMAKE_CURRENT_SOURCE_DIR}/wowless/runner.lua
  wowless.luaobject=c
  wowless.secure=c
  wowless.uiobject=c
  toolsprettywrite=p)
target_sources(
  wowlesslib
  PRIVATE wowless/bubblewrap.c
          wowless/ext.c
          wowless/luaobject.c
          wowless/modules/encodingutil.c
          wowless/modules/security.c
          wowless/secure.c
          wowless/stubs.cpp
          wowless/uiobject.c)

add_lua_executable(
  wowless
  ${CMAKE_CURRENT_SOURCE_DIR}/wowless.lua
  argparse
  ${dataluas}
  date
  luaexpat
  minheap
  penlight
  runtimeproducts
  tsort
  wowlesslib
  wowlessrender
  wowlesssqlite
  wowlesstoc
  wowlessutil
  wowlessyaml)

# Wowless runs are resource intensive.
set_property(GLOBAL PROPERTY JOB_POOLS wowless_run=5)

set(outdeps)
set(outs)
set(pngs)
foreach(product ${products})
  add_lua_executable(
    wowless_${product}
    ${CMAKE_CURRENT_SOURCE_DIR}/wowless.lua
    argparse
    datalua_${product}
    date
    luaexpat
    minheap
    penlight
    runtimeproducts
    tsort
    wowlesslib
    wowlessrender
    wowlesssqlite
    wowlesstoc
    wowlessutil
    wowlessyaml)
  set(out products/${product}/log.txt)
  list(APPEND outs ${out})
  list(APPEND outdeps stamp_${product}_dbdefs stamp_${product}_dblist)
  add_custom_target(
    ${product} DEPENDS wowless_${product} testaddon.txt ${product}_addon.txt
                       ${product}_data.sqlite3)
  add_dependencies(${product} stamp_${product}_dbdefs stamp_${product}_dblist)
  add_custom_command(
    OUTPUT ${out}
    COMMAND wowless_${product} run -p ${product} -e5 -o
            ${CMAKE_CURRENT_BINARY_DIR}/${out}
    JOB_POOL wowless_run
    DEPENDS wowless_${product} testaddon.txt ${product}_addon.txt
            ${product}_data.sqlite3
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})
  add_custom_command(
    OUTPUT products/${product}/frame0.yaml products/${product}/frame1.yaml
    COMMAND wowless_${product} run -p ${product} -e0 -o
            ${CMAKE_CURRENT_BINARY_DIR}/products/${product}/frame0.txt --frame0
    JOB_POOL wowless_run
    DEPENDS wowless_${product} ${product}_data.sqlite3
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})
  add_custom_command(
    OUTPUT products/${product}/frame0.png
    COMMAND render products/${product}/frame0.yaml
    DEPENDS render products/${product}/frame0.yaml
            runtime/products/${product}/build.lua)
  add_custom_command(
    OUTPUT products/${product}/frame1.png
    COMMAND render products/${product}/frame1.yaml
    DEPENDS render products/${product}/frame1.yaml
            runtime/products/${product}/build.lua)
  list(APPEND pngs products/${product}/frame0.png
       products/${product}/frame1.png)
endforeach()
add_custom_target(outs DEPENDS ${outs})
add_dependencies(outs ${outdeps})
add_custom_target(pngs DEPENDS ${pngs})
add_dependencies(pngs ${outdeps})

add_lua_executable(
  runtests
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/runtests.lua
  argparse
  ${dataluas}
  date
  luaexpat
  luassert
  minheap
  penlight
  runtimeproducts
  toolsenum
  toolstedit
  toolsxmlcontainment
  tsort
  wowapischema
  wowlessblp
  wowlesslib
  wowlessrender
  wowlesssqlite
  wowlesstoc
  wowlessutil
  wowlessxmlutil
  wowlessyaml)

add_lua_executable(
  generatexmltest ${CMAKE_CURRENT_SOURCE_DIR}/tools/generatexmltest.lua
  argparse penlight toolsutil wowlessyaml)

set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/Wowless)
file(MAKE_DIRECTORY ${d} ${CMAKE_CURRENT_BINARY_DIR}/staging/addon/Wowless)
set(testaddon_outs)
foreach(
  f
  apitemplates.xml
  arraydiff.lua
  asynctests.lua
  debugapis.lua
  errors.lua
  evenmoreintrinsic.xml
  evenmoreintrinsic2.xml
  framework.lua
  framexml.lua
  funtainer.lua
  generated.lua
  import.lua
  importtests.lua
  init.lua
  lateimport.lua
  luaobjects.lua
  statemachine.lua
  templates.lua
  test.lua
  test.xml
  uiobjects.lua
  util.lua)
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/Wowless/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/Wowless/${f})
endforeach()
set(out ${d}/Wowless.toc)
list(APPEND testaddon_outs ${out})
set(tocdeps)
foreach(product ${products})
  list(APPEND tocdeps data/products/${product}/build.yaml
       data/products/${product}/config.yaml)
endforeach()
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc ${out}
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
set(out ${d}/generatedxml.xml)
set(staged ${CMAKE_CURRENT_BINARY_DIR}/staging/addon/Wowless/generatedxml.xml)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${staged}
  COMMAND generatexmltest ${staged}
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPFILE ${staged}.d
  DEPENDS generatexmltest)
add_custom_command(
  OUTPUT ${out}
  COMMAND ${CMAKE_COMMAND} -DSRC=${staged} -DDST_DIR=${d} -P
          ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
  DEPENDS ${staged})
# A purpose-built test addon: files copied from addon/${name}, listed in a
# generated toc in the order given. deps is its Dependencies value, or "".
macro(simpleaddon name deps)
  set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${name})
  foreach(f ${ARGN})
    get_filename_component(sub ${f} DIRECTORY)
    file(MAKE_DIRECTORY ${d}/${sub})
    set(out ${d}/${f})
    list(APPEND testaddon_outs ${out})
    add_custom_command(
      OUTPUT ${out}
      COMMAND
        ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${name}/${f}
        -DDST_DIR=${d}/${sub} -P
        ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
      DEPENDS addon/${name}/${f})
  endforeach()
  set(depargs)
  if(NOT "${deps}" STREQUAL "")
    set(depargs --dependencies=${deps})
  endif()
  set(out ${d}/${name}.toc)
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND gentoc ${depargs} ${out} ${ARGN}
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    DEPENDS gentoc data/products.yaml ${tocdeps})
endmacro()
simpleaddon(WowlessLoadOrderA "" WowlessLoadOrderA.lua)
simpleaddon(WowlessLoadOrderC "" WowlessLoadOrderC.lua)
simpleaddon(WowlessLoadOrderb "" WowlessLoadOrderb.lua)
simpleaddon(WowlessImportDep WowlessImportTransitive sub/inner.lua
            sub/outer.lua module.lua)
simpleaddon(WowlessImportNonDep "" module.lua)
simpleaddon(WowlessImportOptional "" Init.lua module.lua)
simpleaddon(WowlessImportTransitive "" module.lua)
# WowlessBindings declares bindings with and without bodies, including CLICK
# ones, to test how the client lists them. Bindings.xml is loaded by name, not
# from the toc.
set(a WowlessBindings)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
foreach(f Bindings.xml ${a}.lua)
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc ${out} ${a}.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
# WowlessLoadErrors errors deliberately as it loads. It is LoadOnDemand, so a
# test can load it under its own error handler. Its syntax errors are copied
# from .txt files, which are deliberately not valid Lua.
set(a WowlessLoadErrors)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
foreach(f last.lua rt.lua rtx.lua x.xml)
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
foreach(f syn synx)
  set(out ${d}/${f}.lua)
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND ${CMAKE_COMMAND} -E copy
            ${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}.txt ${out}
    DEPENDS addon/${a}/${f}.txt)
endforeach()
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc --loadondemand ${out} rt.lua syn.lua x.xml last.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
# WowlessErrorQueue errors deliberately as it loads, to test which queue its
# messages use. It is LoadOnDemand, so a test can load it with Lua running.
# bad.lua is copied from a .txt file, which is deliberately not valid Lua.
set(a WowlessErrorQueue)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
foreach(f lua.lua x.xml)
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
set(out ${d}/bad.lua)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND ${CMAKE_COMMAND} -E copy
          ${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/bad.txt ${out}
  DEPENDS addon/${a}/bad.txt)
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc --loadondemand ${out} bad.lua x.xml lua.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
# WowlessHookTaint hooks a FrameXML script handler with a secure function. It is
# LoadOnDemand, so a test can load it with Lua running.
set(a WowlessHookTaint)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
set(out ${d}/lua.lua)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND
    ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/lua.lua
    -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
  DEPENDS addon/${a}/lua.lua)
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc --loadondemand ${out} lua.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
# WowlessBrokenScripts binds script handlers whose text does not compile. It is
# LoadOnDemand, so a test can load it with Lua running.
set(a WowlessBrokenScripts)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
set(out ${d}/x.xml)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND
    ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/x.xml
    -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
  DEPENDS addon/${a}/x.xml)
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc --loadondemand ${out} x.xml
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
# WowlessXmlOperations raises messages as it loads, from its XML elements and
# from CreateFrame calls with its templates, some nested in OnLoads, to test
# when each operation reports them. It is LoadOnDemand, so a test can load it.
set(a WowlessXmlOperations)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
file(MAKE_DIRECTORY ${d})
foreach(f lua.lua x.xml)
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc --loadondemand ${out} x.xml lua.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps})
set(a WowlessChunkNames)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
foreach(
  f
  Case.lua
  RootOnly.lua
  Sub/Back.lua
  Sub/Dots.lua
  Sub/Fwd.lua
  Sub/Inc.xml
  WowlessChunkNames.lua
  Xml.xml
  XmlCase.lua
  XmlDots.lua
  XmlScript.lua)
  get_filename_component(fdir ${d}/${f} DIRECTORY)
  file(MAKE_DIRECTORY ${fdir})
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${fdir} -P
      ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
# TOC entries deliberately vary separators, case, and .. relative to the files
# on disk; the addon records the chunkname each one is loaded under.
add_custom_command(
  OUTPUT ${out}
  COMMAND gentoc ${out} WowlessChunkNames.lua Sub\\Back.lua Sub/Fwd.lua
          Sub\\..\\Sub\\Dots.lua CASE.LUA Xml.xml
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps}
  VERBATIM)
set(a WowlessRepeatLoad)
set(d ${CMAKE_CURRENT_BINARY_DIR}/addon/${a})
foreach(
  f
  Again.lua
  Case.lua
  Dot.lua
  Dup.lua
  First.xml
  Late.lua
  Slash.lua
  Sub/Mid.lua
  Sub/Sep.lua
  Xml.xml)
  get_filename_component(fdir ${d}/${f} DIRECTORY)
  file(MAKE_DIRECTORY ${fdir})
  set(out ${d}/${f})
  list(APPEND testaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/${a}/${f}
      -DDST_DIR=${fdir} -P
      ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/${a}/${f})
endforeach()
set(out ${d}/${a}.toc)
list(APPEND testaddon_outs ${out})
# A comment line and two blank lines precede the file entries. Dup.lua is listed
# three times; Case.lua, Sub/Sep.lua, Dot.lua, Slash.lua, and Sub/Mid.lua are
# each listed twice under different spellings. Xml.xml loads Dup.lua and
# Again.lua yet again. First.xml loads Late.lua before the TOC lists it.
add_custom_command(
  OUTPUT ${out}
  COMMAND
    gentoc ${out} "# comment" "" "" Again.lua Dup.lua Dup.lua Dup.lua Case.lua
    CASE.lua Sub/Sep.lua Sub\\Sep.lua Dot.lua Sub/../Dot.lua Xml.xml First.xml
    Late.lua Slash.lua ./Slash.lua Sub/Mid.lua Sub/./Mid.lua
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
  DEPENDS gentoc data/products.yaml ${tocdeps}
  VERBATIM)
add_custom_command(
  OUTPUT testaddon.txt
  COMMAND ${CMAKE_COMMAND} -E touch testaddon.txt
  DEPENDS ${testaddon_outs})

# Built outside of addon/ so it isn't swept up by other tests' otherAddonDirs
# parent-directory addon discovery (see wowless/modules/loader.lua).
set(d ${CMAKE_CURRENT_BINARY_DIR}/eluneaddon/EluneTest)
file(MAKE_DIRECTORY ${d})
set(eluneaddon_outs)
foreach(f case.lua check.lua EluneTest.toc)
  set(out ${d}/${f})
  list(APPEND eluneaddon_outs ${out})
  add_custom_command(
    OUTPUT ${out}
    COMMAND
      ${CMAKE_COMMAND} -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/addon/EluneTest/${f}
      -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
    DEPENDS addon/EluneTest/${f})
endforeach()
set(out ${d}/luatest_scriptcases.lua)
list(APPEND eluneaddon_outs ${out})
add_custom_command(
  OUTPUT ${out}
  COMMAND
    ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/elune/tests/luatest_scriptcases.lua
    -DDST_DIR=${d} -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/copy_executable.cmake
  DEPENDS elune/tests/luatest_scriptcases.lua)
add_custom_command(
  OUTPUT eluneaddon.txt
  COMMAND ${CMAKE_COMMAND} -E touch eluneaddon.txt
  DEPENDS ${eluneaddon_outs})

set(specs
    spec/addon/arraydiff_spec.lua
    spec/addon/framework_spec.lua
    spec/addon/statemachine_spec.lua
    spec/addon/util_spec.lua
    spec/data/apis_spec.lua
    spec/data/config_spec.lua
    spec/data/docs_spec.lua
    spec/data/events_spec.lua
    spec/data/impl_spec.lua
    spec/data/luaobjects_spec.lua
    spec/data/schema_coverage_spec.lua
    spec/data/scripttypes_spec.lua
    spec/data/sql_spec.lua
    spec/data/stringenums_spec.lua
    spec/data/structures_spec.lua
    spec/data/test_spec.lua
    spec/data/uiobjectimpl_spec.lua
    spec/data/uiobjects_spec.lua
    spec/data/xml_spec.lua
    spec/data/yaml_spec.lua
    spec/elune_spec.lua
    spec/tools/enum_spec.lua
    spec/tools/prettywrite_spec.lua
    spec/tools/tedit_spec.lua
    spec/tools/xmlcontainment_spec.lua
    spec/wowapi/schema_spec.lua
    spec/wowapi/yaml_spec.lua
    spec/wowless/addon_spec.lua
    spec/wowless/blp_spec.lua
    spec/wowless/bubblewrap_spec.lua
    spec/wowless/hlist_spec.lua
    spec/wowless/modules/errorhandler_spec.lua
    spec/wowless/modules/imports_spec.lua
    spec/wowless/modules/scripterrorqueue_spec.lua
    spec/wowless/modules/security_spec.lua
    spec/wowless/modules/vfs_spec.lua
    spec/wowless/modules/warningqueue_spec.lua
    spec/wowless/modules/xml_spec.lua
    spec/wowless/sqlite_spec.lua
    spec/wowless/toc_spec.lua
    spec/wowless/util_spec.lua)
add_custom_command(
  COMMENT "Running tests"
  OUTPUT test.out
  COMMAND runtests -o ${CMAKE_CURRENT_BINARY_DIR}/test.out ${specs}
  DEPENDS runtests
          addons.txt
          ${schemadbs}
          ${specs}
          spec/wowless/temp.blp
          testaddon.txt
          eluneaddon.txt
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})
add_custom_target(test DEPENDS test.out)

add_lua_executable(yamlfmt ${CMAKE_CURRENT_SOURCE_DIR}/tools/yamlfmt.lua
                   penlight wowlessyaml)

find_package(SDL3 CONFIG REQUIRED)
find_package(SDL3_image CONFIG REQUIRED)
lua2c(toolssdl tools.sdl=c)
target_sources(toolssdl PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/tools/sdl.c)
target_link_libraries(
  toolssdl
  PRIVATE
    SDL3::SDL3
    $<IF:$<TARGET_EXISTS:SDL3_image::SDL3_image-shared>,SDL3_image::SDL3_image-shared,SDL3_image::SDL3_image-static>
)
add_lua_executable(
  render
  ${CMAKE_CURRENT_SOURCE_DIR}/tools/sdlrender.lua
  argparse
  penlight
  toolssdl
  toolstactless
  wowlessblp
  wowlessutil
  wowlessyaml)

find_package(Git REQUIRED)
add_custom_target(
  bump-dbdefs
  COMMAND ${GIT_EXECUTABLE} -C vendor/dbdefs checkout master
  COMMAND ${GIT_EXECUTABLE} -C vendor/dbdefs pull
  WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR})

add_lua_executable(warnings ${CMAKE_CURRENT_SOURCE_DIR}/tools/warnings.lua
                   wowlessyaml)
