**** LP spillover, descriptive charts 	*****
**** Alexander Jung *****
**** December 16, 2026 *****


*** note for bank bond yields heterogeneity choose sample 2



clear
capture graph drop _all
cap drop all


* choose directory here
global root "J:/spillover"


****************************************************
* 1. LOAD AND MERGE DATA
****************************************************
use "$root\vardailyfactors3.dta

*use "E:\LocalProjections\RR_monetary_shock_quarterly.dta"


**** Next, merge the bankvariable data for the euro area from the ECB SDW

*merge 1:1 date using lpiv_15Mar2022.dta
merge 1:1 date using "$root\vardailydataset_082023.dta"
drop _merge


****************************************************
* 2. PREPARE GJ DATA (clean + collapse correctly)
****************************************************
* Replication data with shocks from Jaro 2024 and JK 2025
*--- First, prepare the using dataset ---
preserve
use "$root\GJ_LPreplication_daily.dta", clear

gen date = time
format date %td
keep if date >= td(01jan1999)

* Correct collapse
ds date lsap, not
collapse (mean) `r(varlist)' (sum) lsap, by(date)

rename lsap lsap_gj

tempfile gjdata
save `gjdata'
restore


*--- Now merge with your current dataset ---
* Ensure your master date variable is Stata date
* (if already %td, this step is safe anyway)
format date %td

* Restrict master to same period if needed
*keep if date >= td(01jan1999)
merge m:1 date using `gjdata'
drop _merge


************************************************************************

**** tsset to use time series commands
tsset date
*gen time= _n
*tsset time


*
**** Descriptive charts for Monetary policy shock decomposition
*** Use Georgiadis and Jarocinski (2025)
*** Fed monetary policy shocks (Jarocinski, 2024 and Jarocinski and Karadi, 2025)
preserve

* need to manually change dates in year format

keep if FOMC==1 & date>td(01oct2008) & date<=td(31jan2020)

label variable cmp "CMP"
label variable ofg "OFG"
label variable lsap_gj "LSAP"
label variable dfg "DFG"


* Define the specific event dates

local QE1 18mar2009         // Start of QE1 
local OperationTwist 21sep2011 // Operation Twist
local NoTaper 18sep2013     // No Taper
local Patience 17dec2014    // "Patience" added to FOMC statement
local COVID 31jan2020    // "Outbreak of COVID-19


twoway (line cmp date, sort lcolor(green) lpattern(dash)) ///
 (line ofg date, sort  lcolor(blue) lpattern(solid)) ///
 (line lsap_gj date, sort lcolor(red) lpattern(solid)) ///
 (line dfg date, sort lcolor(orange) lpattern(solid)) , ///
  tline(`QE1' `OperationTwist' `NoTaper' `Patience' `COVID', lcolor(black) lpattern(dash))  ///
  ttext(6.5 `QE1' "QE") ///
 ttext(6.5 `OperationTwist' "Operation Twist") ///
 ttext(6.5 `NoTaper' "No Taper") ///
 ttext(6.5 `Patience' "Patience") ///
 ttext(6.5 `COVID' "COVID") ///
 ytitle("in basis points") ///
 xtitle("") ///
 title("") ///
 xlabel( ///
 `=td(01jan2008)' ///
 `=td(01jan2010)' ///
 `=td(01jan2012)' ///
 `=td(01jan2014)' ///
 `=td(01jan2016)' ///
 `=td(01jan2018)' ///
 `=td(01jan2020)', ///
 format(%tdCY)) ///
 xlabel(,nogrid) ///
 ylabel(,grid glpattern(solid)) ///
 legend(rows(4) size(small) position(6) ring(1) region(lcolor(black) fcolor(white))) ///
 legend(order(1 "Conventional monetary policy (CMP)" 2 "Odyssean Forward guidance (OFG)" 3 "Large-scale asset purchases (LSAP)" 4 "Delphic Forward guidance (DFG)")) ///
 graphregion(color(white)) ///
 plotregion(style(none) color(white))
 
graph save Graph "$root\Figure1.gph", replace
restore
graph export "$root\Figure1.png", replace width(3000)

*** Fed monetary policy shocks (Swanson, 2021)
*** Use Swanson (2021)
preserve

* need to manually change dates in year format

keep if FOMC==1 & date>td(01oct2008) & date<=td(30jun2019)

label variable ffr "CMP"
label variable fg "FG"
label variable lsap "LSAP"

* Define the specific event dates
local QE1 18mar2009         // Start of QE1 
local OperationTwist 21sep2011 // Operation Twist
local NoTaper 18sep2013     // No Taper
local Patience 17dec2014    // "Patience" added to FOMC statement

twoway (line ffr date, sort lcolor(green) lpattern(dash)) ///
 (line fg date, sort  lcolor(blue) lpattern(solid)) ///
 (line lsapminus date, sort lcolor(red) lpattern(solid)) , ///
 tline(`QE1' `OperationTwist' `NoTaper' `Patience', lcolor(black) lpattern(dash))  ///
 ttext(2.5 `QE1' "QE") ///
 ttext(2.5 `OperationTwist' "Operation Twist") ///
 ttext(2.5 `NoTaper' "No Taper") ///
 ttext(2.5 `Patience' "Patience") ///
 ytitle(standard deviation) ///
 xtitle("") ///
 title("") ///
 xlabel( ///
 `=td(01jan2008)' ///
 `=td(01jan2010)' ///
 `=td(01jan2012)' ///
 `=td(01jan2014)' ///
 `=td(01jan2016)' ///
 `=td(01jan2018)' ///
 `=td(01jan2020)', ///
 format(%tdCY)) ///
 xlabel(,nogrid) ///
 ylabel(,grid glpattern(solid)) ///
 legend(rows(3) size(small) position(6) ring(1) region(lcolor(black) fcolor(white))) ///
 legend(order(1 "Conventional monetary policy (FFR)" 2 "Forward guidance (FG)" 3 "Large-scale asset purchases (LSAP)" )) ///
 graphregion(color(white)) ///
 plotregion(style(none) color(white))

graph save Graph "$root\FigureA1.gph", replace
restore

graph export "$root\FigureA1.png", replace width(3000)

****************************************************
* Descriptive charts for financial conditions: MONTHLY
****************************************************
use "$root\monthlyfactorsdataset.dta", clear
tsset month_date

* Bank health index used in the LPs (saved earlier in the appendix code)
merge 1:1 month_date using "$root\bankhealth_reconstructed.dta", ///
    keepusing(hb_est) nogenerate

* Sample window: fixed axis 2008m1-2020m1
local start = tm(2008m1)
local end   = tm(2020m1)
local sample "if inrange(month_date, `start', `end')"

* Common x-axis: fixed range, so all four panels align
* even where a series starts later than 2008
local xopts xlabel(`=tm(2008m1)' `=tm(2010m1)' `=tm(2012m1)' `=tm(2014m1)' ///
    `=tm(2016m1)' `=tm(2018m1)' `=tm(2020m1)', format(%tmCY) nogrid) ///
    xscale(range(`start' `end')) xtitle("") ylabel(, grid glpattern(solid))
local gopts graphregion(color(white)) plotregion(style(none) color(white))

****************************************************
* 1. Bond yields
****************************************************
twoway (line bankbondyields month_date `sample', sort lcolor(blue) lpattern(solid)) ///
       (line ea2yr month_date `sample', sort lcolor(green) lpattern(dash)), ///
    ytitle("In percent") title("Bond yields") `xopts' `gopts' ///
    legend(rows(2) size(small) position(6) ring(1) region(lcolor(black) fcolor(white)) ///
    order(1 "Bank bond yields (average)" 2 "Government bond yields (2 years)"))
graph save Graph2a, replace

****************************************************
* 2. Credit risk
****************************************************
twoway (line edf_ea month_date `sample', sort lcolor(blue) lpattern(solid)) ///
       (line edf_nfc month_date `sample', sort lcolor(green) lpattern(dash)), ///
    ytitle("In percent") title("Credit risk") `xopts' `gopts' ///
    legend(rows(2) size(small) position(6) ring(1) region(lcolor(black) fcolor(white)) ///
    order(1 "Expected default frequency (European banks)" ///
          2 "Expected default frequency (European non-financial firms)"))
graph save Graph2b, replace

****************************************************
* 3. Bank stock prices (log levels)
****************************************************
capture drop lbankstoxx lstoxx50
gen lbankstoxx = log(bankstoxx_level)
gen lstoxx50   = log(stoxx50_level)
label variable lbankstoxx "Euro Stoxx Banks"
label variable lstoxx50   "Euro Stoxx 50"

twoway (line lbankstoxx month_date `sample', sort lcolor(blue) lpattern(solid)) ///
       (line lstoxx50 month_date `sample', sort lcolor(green) lpattern(dash)), ///
    ytitle("Index in logs") title("Stock prices") `xopts' `gopts' ///
    legend(rows(2) size(small) position(6) ring(1) region(lcolor(black) fcolor(white)) ///
    order(1 "Euro Stoxx Banks" 2 "Euro Stoxx 50"))
graph save Graph2c, replace

****************************************************
* 4. Bank health vs. macro-finance FCI (standardized)
****************************************************
capture drop z_*
foreach v in hb_est macro_fci {
    quietly summarize `v' `sample'
    gen z_`v' = (`v' - r(mean))/r(sd)
}
label variable z_hb_est    "Euro area bank health"
label variable z_macro_fci "Macro-Finance FCI"

twoway (line z_hb_est month_date `sample', sort lcolor(blue) lpattern(solid)) ///
       (line z_macro_fci month_date `sample', sort lcolor(green) lpattern(dash)), ///
    ytitle("Standardized index") title("Financial conditions: banks vs. macro") ///
    `xopts' `gopts' ///
    legend(rows(2) size(small) position(6) ring(1) region(lcolor(black) fcolor(white)) ///
    order(1 "Euro area bank health" 2 "Macro-Finance FCI"))
graph save Graph2d, replace

****************************************************
* Combine and export
****************************************************
graph combine Graph2a.gph Graph2c.gph Graph2b.gph Graph2d.gph, ///
    cols(2) xcommon xsize(10) ysize(6)
graph save "$root\Figure2.gph", replace
graph export "$root\Figure2.png", replace width(3000)
