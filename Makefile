PY ?= python3

.PHONY: vectors model dma-packet check vivado-project clean

vectors:
	$(PY) scripts/gen_vectors.py --k 64 --seed 7 --out build/vectors

model: vectors
	$(PY) sim/gemm_ref_run.py --vectors build/vectors/gemm_input.json

dma-packet: vectors
	$(PY) scripts/make_dma_packet.py --vectors build/vectors/gemm_input.json

check:
	$(PY) scripts/check_repo.py

vivado-project:
	vivado -mode batch -source scripts/make_vivado_project.tcl

clean:
	rm -rf build *.jou *.log *.str *.wdb .Xil
