otool -l ~/gcore/core.bundle | grep -E "sectname|segname|addr |size " | paste - - - - | awk "{print}" | head -40
