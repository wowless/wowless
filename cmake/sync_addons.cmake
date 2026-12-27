# Replaces DST with a copy of SRC, with every file executable. DST is removed
# first because file(COPY) skips files whose timestamps are close to equal.
file(REMOVE_RECURSE "${DST}")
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
