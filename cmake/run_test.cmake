# Runs CMD, writing its output to OUT on success and printing it on failure.
execute_process(
  COMMAND ${CMD}
  OUTPUT_VARIABLE output
  ERROR_VARIABLE output
  RESULT_VARIABLE result)
if(NOT result EQUAL 0)
  message("${output}")
  message(FATAL_ERROR "${CMD}: ${result}")
endif()
file(WRITE ${OUT} "${output}")
