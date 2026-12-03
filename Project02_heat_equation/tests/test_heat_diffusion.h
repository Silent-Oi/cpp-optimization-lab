#pragma once

#include <cmath>
namespace heat_diffusion {

void test_numerical_solve_step(const double thermal_diffusivity, const double dt, double tolerance);
void test_numberical_solve(const double thermal_diffusivity, int steps, double dt,
                           double tolerance);

void test_numberical_solve_parallel(const double thermal_diffusivity, const int steps,
                                    const double dt, const std::size_t thread_cout,
                                    const double tolerance);

void test_numerical_solve_step_cuda(const double thermal_diffusivity, const double dt,
                                    const int threads_per_block, const double tolerance);

void test_numerical_solve_cuda(const double thermal_diffusivity, const double dt, const int steps,
                               const int threads_per_block, const double tolerance);

void test_numerical_solve_strips(const double thermal_diffusivity, const double dt, const int steps,
                                 const std::size_t column_strip_count, const double tolerance);

void test_numerical_solve_cuda_tiled(const double thermal_diffusivity, const double dt,
                                     const int steps, const double tolerance);

void test_numerical_solve_step_cuda_tiled(const double thermal_diffusivity, const double dt,
                                          const double tolerance);

}  // namespace heat_diffusion
