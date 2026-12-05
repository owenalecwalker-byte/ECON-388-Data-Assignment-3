//defububg repository
global repo "https://raw.githubusercontent.com/owenalecwalker-byte/ECON-388-Data-Assignment-3/main"


****IMPORTING AND CLEANING DATA****
//installing packages to more easily export summary statistics
ssc install estout


//importing chat.dta and renaming country variable
copy "$repo/chat.dta" "chat.dta", replace
use chat.dta, clear
rename country_name country
tempfile chat
save `chat'

//importing crosswalk
copy "$repo/country_crosswalk.dta" "country_crosswalk.dta",replace
use country_crosswalk.dta, clear
tempfile crosswalk
save `crosswalk'


//importing pwt1001
copy "$repo/pwt1001.dta" "pwt1001.dta", replace
use pwt1001.dta, clear


//merging pwt1001 with crosswalk 
merge m:1 country using `crosswalk'
replace country = standardized_country if _merge ==3
drop standardized_country _merge


//merging pwt1001 and chat, removing unmatched data
merge 1:1 country year using `chat'
keep if _merge == 3
drop _merge

//keeping only years between 1970 and 1999
keep if year >= 1970
keep if year <=2000


//establishing test variables
local telecom cellphone newspaper radio telephone tv
local agr ag_harvester ag_milkingmachine ag_tractor fert_total irrigatedarea
local transport aviationpkm aviationtkm railpkm railtkm vehicle_car vehicle_com

local test_variables `transport'


//keeping only variables of interest
keep country year rgdpe pop emp ctfp hc irr delta xr ck `test_variables'


//adjusting variables for population as appropriate
gen rgdpepc = rgdpe / pop
gen emprate = emp / pop * 100
local adjustforpop `test_variables'

foreach var of local adjustforpop{
	gen `var'_pht = `var' / (pop * 10)
} 

//creating dummy variable =1 if country is considered developed
local developedcountries `" "'France'" "'Germany'" "'Italy'" "'Japan'" "'United Kingdom'" "'United States'" "'
gen developed = 0
replace developed = 1 if inlist(country, "France", "Germany", "Italy", "Japan", "United Kingdom", "United States")


//calculating growth rate variables for gdp, technologies
encode country, gen(country_id)
xtset country_id year
local makegrowthrate rgdpepc `test_variables' pop emprate ctfp hc irr delta xr ck
foreach var of local makegrowthrate {
	gen `var'_gr = 100 * (F.`var' - `var') / `var'
}


local test_variables_gr
foreach var of local test_variables {
	local test_variables_gr `test_variables_gr' `var'_gr
}


//compiling lagged  versions of each test variable
local test_variables_gr_lagged
foreach var of local test_variables_gr {
	gen `var'_lagged = L.`var'
	local test_variables_gr_lagged `test_variables_gr_lagged' `var'_lagged
}


//listing control statistics
local control_stats emprate_gr ctfp_gr hc_gr ck_gr pop_gr

//discarded control statistics
local discarded_control pop emprate ctfp hc irr delta xr ck irr_gr delta_gr xr_gr delta_gr


//saving to file
save "Data_Assignment_3.dta", replace



*******
****CALCULATING AND EXPORTING SUMMARY STATISTICS****
*******

local summary_stats rgdpepc_gr `test_variables_gr' `control_stats' developed
estpost summarize `summary_stats'
esttab using "summary_stats.csv", cells("count mean sd min max") replace







*******
****CALCULATING RGDP AND TECH GROWTH RATES FOR DEVELOPED AND NON DEVELOPED COUNTRIES****
*******

//collapsing all growthrates by year and developed, preserving the total weigthed average
preserve

collapse (mean) rgdpepc_gr `test_variables_gr' [aw=pop], by(developed year)

tempfile grouped_means
save `grouped_means'

restore

collapse (mean) rgdpepc_gr `test_variables_gr' [aw=pop], by(year)

gen developed = 2

append using `grouped_means'
sort developed
sort year


//generating line_plots for all growthrates
twoway (line rgdpepc_gr year if developed == 0) ///
(line rgdpepc_gr year if developed == 1) ///
(line rgdpepc_gr year if developed == 2), ///
name(rgdpepc_grlineplot, replace) ///
ytitle("Growth Rates(as %)", size(small)) title("rgdpepc", size(medsmall)) ///
legend(label(1 "Not Developed") label(2 "Developed") label(3 "Weighted Avg"))

local growthrate_lineplots rgdpepc_grlineplot

foreach var of local test_variables_gr {
	local subtitle = subinstr("`var'", "(mean) ", "_gr", .)

	twoway (line `var' year if developed == 0) ///
	(line `var' year if developed == 1) ///
	(line `var' year if developed == 2), ///
	name(`var'lineplot, replace) ///
	ytitle("Growth Rates(as %)", size(small)) title("`subtitle'", size(medsmall)) ///
	legend(label(1 "Not Developed") label(2 "Developed") label(3 "Weighted Avg"))

	local growthrate_lineplots `growthrate_lineplots' `var'lineplot
}

graph combine `growthrate_lineplots', cols(2) title("Growth Rates Over Time") name(growth_rates, replace)


//generate growth_rates by development status
local plots "(line rgdpepc_gr year, lwidth(thick))"

foreach var of local test_variables_gr {
	local plots `"`plots' (line `var' year, lwidth(thin))"' 
}

twoway `plots' if developed == 0, ///
yscale(range(-20 50)) ylabel(-20(20)50) ///
legend(off) ///
ytitle("Growth Rates(as percentages)") title("Not Developed") ///
name(undevelopedlineplot, replace)
 
twoway `plots' if developed == 1, ///
yscale(range(-20 50)) ylabel(-20(20)50) ///
legend(off) ///
ytitle("Growth Rates(as percentages)") title("Developed") ///
name(developedlineplot, replace)
 
twoway `plots' if developed == 2, ///
yscale(range(-20 50)) ylabel(-20(20)50) ///
legend(label(1 "rgdpepc") label(2 "aviationpkm") label(3 "aviationtkm") ///
label(4 "railpkm") label(5 "railtkm") label(6 "vehicle_car") label(7 "vehicle_com")) ///
ytitle("Growth Rates(as percentages)") title("Weighted Average") ///
name(weighted_averagelineplot, replace)


 
graph combine undevelopedlineplot developedlineplot weighted_averagelineplot, cols(2) title("Growth Rates Over Time by Development Status")

save "avg_growth_rates.dta", replace



*******
****RUNNING REGRESSIONS****
*******
use "Data_Assignment_3.dta", clear


//MODEL 1 including lagged versions of technology growth rates
reg rgdpepc_gr `test_variables_gr' `test_variables_gr_lagged' `control_stats'
estimates store model1

test `test_variables_gr_lagged'

//MODEL 2 including additional control variables
reg rgdpepc_gr `test_variables_gr' `control_stats' `discarded_control'
estimates store model2

test `discarded_control'


//MODEL 3 excluding control variables related to broad technological progress
reg rgdpepc_gr `test_variables_gr' emprate_gr pop_gr
estimates stor model3


//FINAL MODEL
reg rgdpepc_gr `test_variables_gr' `control_stats'
estimates store finalmodel

test aviationpkm_gr aviationtkm_gr railpkm_gr vehicle_car_gr vehicle_com_gr

//exporting final model results

esttab finalmodel using "finalmodel_results.csv", ///
    replace ///
    cells(b(star fmt(3)) se(par fmt(3))) ///
    stats(N r2 r2_a F rmse, ///
        labels("Observations" "R-squared" "Adjusted R-squared" ///
               "F-statistic" "Root MSE")) ///
    star(* 0.10 ** 0.05 *** 0.01) ///
    mtitles("Final Model") ///
    label


esttab model1 model2 model3 using "additional_models_results.csv", replace

