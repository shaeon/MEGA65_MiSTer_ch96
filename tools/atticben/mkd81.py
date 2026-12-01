# Crea ATTICBEN.D81 con atticben.prg (usa el generador de ../attictest/mkd81.py)
import sys, os
here = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(here, '..', 'attictest', 'mkd81.py')).read()
src = src[:src.index('make_d81([(b"ATTICTEST"')]
exec(src)
make_d81([(b"ATTICBEN", open(os.path.join(here, 'atticben.prg'), 'rb').read())],
         os.path.join(here, 'ATTICBEN.D81'), name=b"ATTICBEN")
