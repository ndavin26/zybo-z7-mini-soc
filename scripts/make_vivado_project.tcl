
set proj_name zybo_z7_mini_soc
set proj_dir  ./build/vivado_$proj_name

file mkdir ./build
create_project $proj_name $proj_dir -part xc7z020clg400-1 -force
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

add_files -norecurse {
  rtl/include/soc_pkg.sv
  rtl/accel/gemm_int8_tile.sv
  rtl/accel/gemm_mmio_simple.sv
  rtl/accel/gemm_axil_slave.sv
  rtl/accel/gemm_axis_dma_shell.sv
  rtl/cpu/tiny_soc_ram.sv
  rtl/cpu/rv32im_5stage_lite.sv
  rtl/top/mini_soc_sim_top.sv
  rtl/top/zybo_z7_20_top.sv
}

set_property top zybo_z7_20_top [current_fileset]
update_compile_order -fileset sources_1

puts "Project created at $proj_dir"
