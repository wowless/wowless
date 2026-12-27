# Replaces the addons in DST with the ones in SRC, with every file executable.
# DST can hold other things too, so only directories containing a toc are
# removed. They are removed because file(COPY) skips files whose timestamps are
# close to equal.
file(GLOB tocs "${DST}/*/*.toc")
foreach(toc IN LISTS tocs)
  get_filename_component(dir "${toc}" DIRECTORY)
  file(REMOVE_RECURSE "${dir}")
endforeach()
file(
  COPY "${SRC}/"
  DESTINATION "${DST}"
  FILE_PERMISSIONS
    OWNER_READ
    OWNER_WRITE
    OWNER_EXECUTE
    GROUP_READ
    GROUP_EXECUTE
    WORLD_READ
    WORLD_EXECUTE)
