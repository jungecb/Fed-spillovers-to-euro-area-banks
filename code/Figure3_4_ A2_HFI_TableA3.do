**** LP spillover 	*****
**** Alexander Jung *****
**** December 15, 2026 *****

*ssc install newey2

clear
graph drop _all
cap drop all

* choose directory here
global root "J:/spillover"

global OUTDIR "$root/output"

****************************************************
* 1. LOAD AND MERGE DATA
****************************************************
use "$root\vardailyfactors3.dta"


**** Next, merge the bankvariable data for the euro area from the ECB SDW

*merge 1:1 date using lpiv_15Mar2022.dta
merge 1:1 date using "$root\vardailydataset_082023.dta"
drop _merge


****************************************************
* 2. PREPARE GJ DATA (clean + collapse correctly)
****************************************************
*--- First, prepare the using dataset ---
preserve
use "$root\GJ_LPreplication_daily.dta", clear

gen date = time
format date %td
keep if date >= td(01jan1999) 



* Remove diagnostic variable if present
capture drop n_records

* Average non-shock variables; sum all four shock components
ds date cmp ofg lsap dfg, not
local othervars `r(varlist)'

collapse (mean) `othervars' ///
         (sum) cmp ofg lsap dfg, by(date)

rename lsap lsap_gj
isid date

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
tab _merge
drop _merge


****************************************************
* ZLB DUMMY
****************************************************

gen ZLB = 0
replace ZLB = 1 if inrange(date, td(01dec2008), td(01dec2015))

****************************************************
* 3. TIME SERIES SETUP 
****************************************************


* Flag excluded events, but retain dates for leads and lags
gen byte excluded_event = inlist(date, ///
    td(08oct2008), td(25nov2008), td(04nov2009), td(03nov2010), ///
    td(02nov2011), td(01aug2012), td(01may2013), td(31jul2013))

replace excluded_event = 1 if inlist(date, ///
    td(28apr2010), td(09aug2011))
	
* Remove inherited GJ time variable
capture drop time

* Build sequential trading-day index
sort date

capture drop time_td
gen time_td = _n

tsset time_td

* standardisations a la GJ_LPreplication_daily
foreach cc of global lp_depvar {
    ipolate `cc' time_td, gen(`cc'_intpol)
    drop `cc'
    rename `cc'_intpol `cc'
}




****************************************************
* 4. FILL SHOCKS WITH ZERO 
****************************************************

foreach cc in cmp ofg lsap_gj dfg {
    replace `cc' = 0 if missing(`cc')
}


****************************************************
* 6. DEFINE RETURNS (correct units!)
****************************************************


*--------------------------------------------------*
* 2. HFI transformations (EVENT WINDOWS)
*--------------------------------------------------*
gen bankstocks = bankstoxx_level 
gen stocks = stoxx50_level

*-------------------------------*
* A. Stocks
*-------------------------------*

foreach var of varlist ///
    bankstocks stocks ///
    bankstocks_de bankstocks_fr ///
    bankstocks_it bankstocks_es {

    forvalues h=0/1 {

        gen `var'`h' = ///
            100*(log(f`h'.`var') - log(l.`var'))

        label variable `var'`h' "`var', h=`h'"
    }
}



*-------------------------------*
* B. Exchange rate (log → percent)
*-------------------------------*
foreach var of varlist lusdeur {

    forvalues h = 0/1 {
        gen `var'`h' = 100 * (f`h'.`var' - l.`var')
        label variable `var'`h' "`var' (%), h=`h'"
    }
}


*-------------------------------*
* C. Bond yields (→ basis points)
*-------------------------------*
foreach var of varlist ///
    bankbondyields bankbondyields_sen bankbondyields_sub ///
    fed2yr fed5yr fed10yr ///
    ea2yr ea5yr ea10yr ///
    bankbonds_de bankbonds_fr bankbonds_it bankbonds_es ///
    NFCbondyields {

    forvalues h = 0/1 {
        gen `var'`h' = 100 * (f`h'.`var' - l.`var')
        label variable `var'`h' "`var' (bp), h=`h'"
    }
}


*-------------------------------*
* D. Other variables (levels)
*-------------------------------*
foreach var of varlist ///
    dtd_ea edf_ea cds5yr macrofci ///
    NFC_edf {

    forvalues h = 0/1 {
        gen `var'`h' = f`h'.`var' - l.`var'
        label variable `var'`h' "`var', h=`h'"
    }
}

****************************************************
* SHORTER EUROPEAN RESPONSE WINDOW
* After-European-close announcements: y(t+1) - y(t)
****************************************************

* Equity: percentage log changes
foreach v in bankstocks stocks ///
    bankstocks_de bankstocks_fr bankstocks_it bankstocks_es {

    gen double `v'_short = 100*(log(F.`v') - log(`v'))
}

* Exchange rate: lusdeur is already logged
gen double lusdeur_short = 100*(F.lusdeur - lusdeur)

* Bond yields: basis points, assuming source yields are in percent
foreach v in ea2yr ea5yr ea10yr ///
    bankbondyields bankbondyields_sen bankbondyields_sub ///
    bankbonds_de bankbonds_fr bankbonds_it bankbonds_es ///
    NFCbondyields {

    gen double `v'_short = 100*(F.`v' - `v')
}

* Credit risk and FCI: retain original source units
foreach v in dtd_ea edf_ea cds5yr macrofci NFC_edf {
    gen double `v'_short = F.`v' - `v'
}

****************************************************
* 2. CREATE LAG VARIABLES 
****************************************************

foreach v in cmp ofg lsap_gj dfg {
    gen L1_`v' = L1.`v'
    gen L2_`v' = L2.`v'
}

* controls
gen L1_ADS = L1.ADS
gen L2_ADS = L2.ADS
gen L1_usdeur = L1.usdeur
gen L2_usdeur = L2.usdeur

*shock list
global slist1 cmp ofg lsap_gj dfg



*Make labels
*Variable labels
label variable bankbondyields0 "Bank bond yields"
label variable bankbondyields1 "Bank bond yields"
label variable NFCbondyields0 "NFC bond yields"
label variable NFCbondyields1 "NFC bond yields"
label variable bankbondyields_sen0 "Bank bond yields (senior)"
label variable bankbondyields_sen1 "Bank bond yields (senior)"
label variable bankbondyields_sub0 "Bank bond yields (subordinated)"
label variable bankbondyields_sub1 "Bank bond yields (subordinated)"
label variable bankstocks0 "Bank stocks (h=0)"
label variable bankstocks1 "Bank stocks (h=1)"
label variable stocks0 "Total stocks (h=0)"
label variable stocks1 "Total stocks (h=1)"
label variable dtd_ea0 "Credit risk banks"
label variable dtd_ea1 "Credit risk banks"
label variable edf_ea0 "Credit risk banks"
label variable edf_ea1 "Credit risk banks"
label variable NFC_edf0 "Credit risk NFCs"
label variable NFC_edf1 "Credit risk NFCs"
label variable cds5yr0 "Credit risk banks"
label variable cds5yr1 "Credit risk banks"
label variable fed2yr0 "US 2 year treasury"
label variable fed2yr1 "US 2 year treasury"
label variable fed5yr0 "US 5 year treasury"
label variable fed5yr1 "US 5 year treasury"
label variable fed10yr0 "US 10 year treasury"
label variable fed10yr1 "US 10 year treasury"
label variable lusdeur0 "USD-EUR exchange rate"
label variable lusdeur1 "USD-EUR exchange rate"
label variable ea2yr0 "EA 2 year gvt. bonds"
label variable ea2yr1 "EA 2 year gvt. bonds"
label variable ea5yr0 "EA 5 year gvt. bonds"
label variable ea5yr1 "EA 5 year gvt. bonds"
label variable ea10yr0 "EA 10 year gvt. bonds"
label variable ea10yr1 "EA 10 year gvt. bonds"


*Shock labels
label variable ns_shock "MPS_ORTH"
label variable ns_shock "MPS"
label variable ffr "FFR"
label variable fg "FG"
label variable lsap "QE"
label variable MP_median "MPS (median)"
label variable CBI_median "CBI (median)"
label variable u1 "CMP"
label variable u2 "Odyssean FG"
label variable u3 "LSAP"
label variable u4 "Delphic FG"
label variable mpu2 "MPU"



	
****************************************************
* 9. LOOP OVER VARIABLES
****************************************************


****************************************************
* 0. PREP: Ensure trading-day index
****************************************************

sort time_td
tsset time_td

****************************************************
* 1. DEFINE SAMPLE (post-crisis)
****************************************************

*baseline sample
*gen post = date >= td(01oct2008) & date <= td(30jun2019)
gen byte post = inrange(date, td(01oct2008), td(31jan2020)) & excluded_event==0

* Check ZLB period only
*gen post = date >= td(16dec2008) & date <= td(16dec2015)


****************************************************
* 3. SUBSET 
****************************************************

keep if post

sort time_td
tsset time_td, force
****************************************************
* STORE SAMPLE STATISTICS
****************************************************

quietly count
scalar N_total = r(N)

quietly count if FOMC == 1
scalar N_FOMC = r(N)

display as text "Total trading-day observations: " ///
    as result scalar(N_total)

display as text "FOMC meetings: " ///
    as result scalar(N_FOMC)

****************************************************
* 4. DEFINE VARIABLE LISTS (NO L. OPERATORS)
****************************************************

local base cmp ofg lsap_gj dfg

local lags ///
    L1_cmp L2_cmp ///
    L1_ofg L2_ofg ///
    L1_lsap_gj L2_lsap_gj ///
    L1_dfg L2_dfg

local macro L1_ADS L2_ADS L1_usdeur L2_usdeur
local control 

****************************************************
* 5. BASELINE REGRESSIONS (STORE COEFFICIENTS ONLY)
****************************************************

tempname basefile

postfile `basefile' str20 varname double nobs ///
    double b_cmp se_cmp b_ofg se_ofg b_lsap se_lsap b_dfg se_dfg ///
    using base_results.dta, replace

foreach varb in ///
    fed2yr0 fed5yr0 fed10yr0 ///
    lusdeur0 lusdeur1 ///
    ea2yr0 ea2yr1 ///
    ea5yr0 ea5yr1 ///
    ea10yr0 ea10yr1 ///
    bankbondyields0 bankbondyields1 ///
    bankbondyields_sen0 bankbondyields_sen1 ///
    bankbondyields_sub0 bankbondyields_sub1 ///
    bankbonds_de0 bankbonds_de1 ///
    bankbonds_fr0 bankbonds_fr1 ///
    bankbonds_it0 bankbonds_it1 ///
    bankbonds_es0 bankbonds_es1 ///
    bankstocks0 bankstocks1 ///
    bankstocks_de0 bankstocks_de1 ///
    bankstocks_fr0 bankstocks_fr1 ///
    bankstocks_it0 bankstocks_it1 ///
    bankstocks_es0 bankstocks_es1 ///
    edf_ea1 ///
    macrofci1 {

    quietly newey2 `varb' ///
        `base' ///
        `lags' ///
        `macro', lag(5) force

    post `basefile' ("`varb'") (e(N)) ///
        (_b[cmp]) (_se[cmp]) (_b[ofg]) (_se[ofg]) ///
        (_b[lsap_gj]) (_se[lsap_gj]) (_b[dfg]) (_se[dfg])
}

postclose `basefile'

***********************************************************************
* FIGURE A2: SHORTER-WINDOW ROBUSTNESS: SAME REGRESSORS AS FIGURES 3–4
***********************************************************************
preserve

local shortvars ///
    lusdeur_short ///
    ea2yr_short ea5yr_short ea10yr_short ///
    bankbondyields_short ///
    bankbondyields_sen_short bankbondyields_sub_short ///
    bankbonds_de_short bankbonds_fr_short ///
    bankbonds_it_short bankbonds_es_short ///
    bankstocks_short ///
    bankstocks_de_short bankstocks_fr_short ///
    bankstocks_it_short bankstocks_es_short ///
    edf_ea_short macrofci_short

tempfile short_results
tempname P

postfile `P' str32 varname str8 shock ///
    double b se nobs using `short_results', replace

foreach y of local shortvars {
    quietly newey2 `y' `base' `lags' `macro', lag(5) force

    foreach s of local base {
        post `P' ("`y'") ("`s'") ///
            (_b[`s']) (_se[`s']) (e(N))
    }
}

postclose `P'
use `short_results', clear

* Match your existing Figure 3–4 sign convention.
* Valid only if ALL FOUR source shocks are tightening-oriented.
replace b = -b

gen double lb95 = b - invnormal(.975)*se
gen double ub95 = b + invnormal(.975)*se
gen double p_pointwise = 2*normal(-abs(b/se))

sort varname shock

save "$root/FigureA2_coefficients.dta", replace
export excel using "$root/FigureA2_coefficients.xlsx", ///
    firstrow(variables) replace
export delimited using "$root/FigureA2_coefficients.csv", replace

gen byte plotorder = .
local i = 0
foreach y of local shortvars {
    local ++i
    replace plotorder = `i' if varname=="`y'"
}

label define shortlbl ///
    1  "FX (×10)" ///
    2  "EA 2y" 3 "EA 5y" 4 "EA 10y" ///
    5  "EA bank bonds" 6 "Senior" 7 "Subordinated" ///
    8  "DE bonds" 9 "FR bonds" 10 "IT bonds" 11 "ES bonds" ///
    12 "EA equity" 13 "DE equity" 14 "FR equity" ///
    15 "IT equity" 16 "ES equity" ///
    17 "EDF (×100)" 18 "FCI (×100)", replace

label values plotorder shortlbl

* Visualization scaling only; exported coefficients remain unscaled
gen double plot_scale = 1
replace plot_scale = 10 if varname=="lusdeur_short"
replace plot_scale = 100 if ///
    inlist(varname,"edf_ea_short","macrofci_short")

foreach x in b lb95 ub95 {
    replace `x' = `x'*plot_scale
}

local graphs
local i = 0
foreach s in cmp ofg lsap_gj dfg {
    local ++i
    local ttl : word `i' of CMP OFG LSAP DFG
    local col : word `i' of navy forest_green maroon dkorange

    twoway ///
        (rcap ub95 lb95 plotorder if shock=="`s'", ///
            horizontal lcolor(`col')) ///
        (scatter plotorder b if shock=="`s'", ///
            mcolor(`col') msymbol(circle)), ///
        yscale(reverse) ///
        ylabel(1(1)18, valuelabel angle(0) labsize(vsmall) nogrid) ///
        xlabel(, labsize(small) nogrid) ///
        xline(0, lcolor(gs8) lpattern(shortdash)) ///
        yline(11.5, lcolor(gs13)) ///
        title("`ttl'") ///
        xtitle("Response", size(vsmall)) ytitle("") legend(off) ///
        graphregion(color(white)) ///
        name(short_`ttl', replace)

    local graphs `graphs' short_`ttl'
}

graph combine `graphs', cols(2) ///
	xsize(10) ysize(12) ///
    imargin(small) ///
    graphregion(color(white)) ///
    name(FigureA2_combined, replace)

graph export "$root/FigureA2_spillovers.png", ///
    replace width(5000)

restore

****************************************************
* TABLE A3
* JOINT WALD TESTS OF EQUAL COUNTRY RESPONSES
* Pre-specified event horizon: h = 1
****************************************************

local outdir "$root/output"
local h 1
local shocks cmp ofg lsap_gj dfg

tempname W
postfile `W' ///
    str12 asset ///
    byte horizon ///
    str12 test ///
    double Fstat ///
    double df_num ///
    double df_den ///
    double pvalue ///
    long n_dates ///
    using "`outdir'/Wald_equal_country_responses.dta", replace

tempfile daily_master
save `daily_master', replace

foreach dep in bankbonds bankstocks {

    use `daily_master', clear

    local y_de `dep'_de`h'
    local y_fr `dep'_fr`h'
    local y_it `dep'_it`h'
    local y_es `dep'_es`h'

    tempvar nmiss
    egen `nmiss' = rowmiss( ///
        `y_de' `y_fr' `y_it' `y_es' ///
        `base' `lags' `macro' )

    keep if `nmiss' == 0
    drop `nmiss'

    quietly count
    local N_dates = r(N)

    display as text ///
        "Common sample for `dep', h=`h': " ///
        as result `N_dates'

    rename `y_de' y_de
    rename `y_fr' y_fr
    rename `y_it' y_it
    rename `y_es' y_es

    keep time_td date ///
        y_de y_fr y_it y_es ///
        `base' `lags' `macro'

    reshape long y_, i(time_td) j(country) string
    rename y_ y

    gen byte ctry = .
    replace ctry = 1 if country == "de"
    replace ctry = 2 if country == "fr"
    replace ctry = 3 if country == "it"
    replace ctry = 4 if country == "es"

    assert !missing(ctry)

    capture label drop ctrylbl
    label define ctrylbl ///
        1 "Germany" ///
        2 "France" ///
        3 "Italy" ///
        4 "Spain"
    label values ctry ctrylbl

    rename time_td trading_date_id

    quietly regress y ///
        i.ctry ///
        c.cmp##i.ctry ///
        c.ofg##i.ctry ///
        c.lsap_gj##i.ctry ///
        c.dfg##i.ctry ///
        c.L1_cmp##i.ctry ///
        c.L2_cmp##i.ctry ///
        c.L1_ofg##i.ctry ///
        c.L2_ofg##i.ctry ///
        c.L1_lsap_gj##i.ctry ///
        c.L2_lsap_gj##i.ctry ///
        c.L1_dfg##i.ctry ///
        c.L2_dfg##i.ctry ///
        c.L1_ADS##i.ctry ///
        c.L2_ADS##i.ctry ///
        c.L1_usdeur##i.ctry ///
        c.L2_usdeur##i.ctry, ///
        vce(cluster trading_date_id)

foreach s of local shocks {

    quietly testparm ///
        2.ctry#c.`s' ///
        3.ctry#c.`s' ///
        4.ctry#c.`s'

    post `W' ///
        ("`dep'") ///
        (`h') ///
        ("`s'") ///
        (r(F)) ///
        (r(df)) ///
        (r(df_r)) ///
        (r(p)) ///
        (`N_dates')
}
    ************************************************
    * JOINT TEST ACROSS ALL FOUR SHOCKS
    * 12 restrictions = 3 countries x 4 shocks
    ************************************************

    quietly testparm ///
        2.ctry#c.cmp 3.ctry#c.cmp 4.ctry#c.cmp ///
        2.ctry#c.ofg 3.ctry#c.ofg 4.ctry#c.ofg ///
        2.ctry#c.lsap_gj 3.ctry#c.lsap_gj 4.ctry#c.lsap_gj ///
        2.ctry#c.dfg 3.ctry#c.dfg 4.ctry#c.dfg

    * Store the all-shocks test
    post `W' ///
        ("`dep'") ///
        (`h') ///
        ("all") ///
        (r(F)) ///
        (r(df)) ///
        (r(df_r)) ///
        (r(p)) ///
        (`N_dates')

}   

postclose `W'

****************************************************
* RESTORE THE DAILY MASTER DATASET
****************************************************

use `daily_master', clear
sort time_td
tsset time_td, force

****************************************************
* INSPECT AND EXPORT RAW RESULTS
****************************************************

preserve

use "`outdir'/Wald_equal_country_responses.dta", clear

sort asset test
list asset horizon test Fstat df_num df_den pvalue n_dates, ///
    separator(0) noobs

export excel ///
    asset horizon test Fstat df_num df_den pvalue n_dates ///
    using "`outdir'/Wald_equal_country_responses_raw.xlsx", ///
    firstrow(variables) replace

restore

****************************************************
* CREATE PUBLICATION-QUALITY TABLE
****************************************************

preserve

use "`outdir'/Wald_equal_country_responses.dta", clear

****************************************************
* CLEAN SHOCK LABELS
****************************************************

replace test = "lsap" if test == "lsap_gj"

****************************************************
* OUTCOME LABELS AND ORDER
****************************************************

gen byte outcome_order = .

replace outcome_order = 1 if asset == "bankbonds"
replace outcome_order = 2 if asset == "bankstocks"

gen str24 outcome = ""

replace outcome = "Bank bond yields" ///
    if asset == "bankbonds"

replace outcome = "Bank equity prices" ///
    if asset == "bankstocks"

****************************************************
* FORMAT CELLS AS:
* F-statistic [p-value]
****************************************************

gen str24 result = ///
    string(Fstat, "%9.2f") + ///
    " [" + string(pvalue, "%5.3f") + "]"

****************************************************
* RESHAPE TO ONE ROW PER OUTCOME
****************************************************

keep outcome_order outcome horizon test result n_dates

reshape wide result, ///
    i(outcome_order outcome horizon n_dates) ///
    j(test) string

sort outcome_order

order outcome horizon ///
    resultcmp resultofg resultlsap resultdfg ///
    resultall n_dates

****************************************************
* TABLE COLUMN LABELS
****************************************************

label variable outcome    "Outcome"
label variable horizon    "Horizon"
label variable resultcmp  "CMP"
label variable resultofg  "OFG"
label variable resultlsap "LSAP"
label variable resultdfg  "DFG"
label variable resultall  "All shocks"
label variable n_dates    "Trading days"

****************************************************
* EXPORT PUBLICATION TABLE
****************************************************

export excel ///
    outcome horizon ///
    resultcmp resultofg resultlsap resultdfg ///
    resultall n_dates ///
    using "`outdir'/TableA3_joint_country_Wald.xlsx", ///
    sheet("Joint Wald tests") ///
    firstrow(varlabels) replace

save "`outdir'/TableA3_joint_country_Wald.dta", replace

restore

*Table X. Joint tests of equal country responses
* Notes: The table reports cluster-robust Wald (F)-statistics, with (p)-values in brackets, for the null hypothesis that the responses of Germany, France, Italy, and Spain are equal at the pre-specified event horizon (h=1). Shock-specific tests impose three equality restrictions. The "All shocks" test jointly imposes equality across countries for CMP, OFG, LSAP, and DFG and contains twelve restrictions. Standard errors are clustered by trading date, allowing for arbitrary contemporaneous correlation across the four country responses.


****************************************************
* 8. FORMAT TABLE AND CHART
****************************************************

use base_results.dta, clear



* Convert tightening shocks into easing shocks

replace b_cmp  = -b_cmp
replace b_ofg  = -b_ofg
replace b_lsap = -b_lsap
replace b_dfg  = -b_dfg




tempfile chartdata
save `chartdata'

****************************************************
* EXPORT FIGURE 3/4 ESTIMATES (unscaled, easing-signed)
****************************************************
preserve
use `chartdata', clear
reshape long b_ se_, i(varname) j(shock) string
rename (b_ se_) (b se)
gen lb95 = b - 1.96*se
gen ub95 = b + 1.96*se
gen t    = b/se
gen p    = 2*(1-normal(abs(t)))
gen figure = 3
replace figure = 4 if inlist(varname,"bankstocks1","bankstocks_de1","bankstocks_fr1","bankstocks_it1","bankstocks_es1","edf_ea1","macrofci1")
gen plot_scale = 1
replace plot_scale = 10  if varname=="lusdeur1"
replace plot_scale = 100 if inlist(varname,"edf_ea1","macrofci1")
gen horizon = real(substr(varname,-1,1))
gen unit = "basis points"
replace unit = "percent"      if strpos(varname,"stocks") | strpos(varname,"lusdeur")
replace unit = "index points" if inlist(varname,"edf_ea1","macrofci1")
order figure varname shock horizon unit b se lb95 ub95 t p nobs plot_scale
sort figure varname shock
export excel using "$root/Figure3and4_coefficients.xlsx", firstrow(variables) replace
export delimited using "$root/Figure3and4_coefficients.csv", replace
save "$root/Figure3and4_coefficients.dta", replace
restore

****************************************************
* KEEP ONLY ECONOMICALLY RELEVANT RESPONSES
****************************************************

use `chartdata', clear

gen plotorder = .

replace plotorder = 1  if varname=="fed2yr0"
replace plotorder = 2  if varname=="fed5yr0"
replace plotorder = 3  if varname=="fed10yr0"

replace plotorder = 5  if varname=="lusdeur1"

replace plotorder = 7  if varname=="ea2yr1"
replace plotorder = 8  if varname=="ea5yr1"
replace plotorder = 9  if varname=="ea10yr1"

replace plotorder = 11 if varname=="bankbondyields1"
replace plotorder = 12 if varname=="bankbondyields_sen1"
replace plotorder = 13 if varname=="bankbondyields_sub1"

replace plotorder = 15 if varname=="bankbonds_de1"
replace plotorder = 16 if varname=="bankbonds_fr1"
replace plotorder = 17 if varname=="bankbonds_it1"
replace plotorder = 18 if varname=="bankbonds_es1"

keep if plotorder<.

tempfile funding
save `funding'

use `chartdata', clear

gen plotorder = .

replace plotorder = 1 if varname=="bankstocks1"
replace plotorder = 2 if varname=="bankstocks_de1"
replace plotorder = 3 if varname=="bankstocks_fr1"
replace plotorder = 4 if varname=="bankstocks_it1"
replace plotorder = 5 if varname=="bankstocks_es1"
replace plotorder = 6 if varname=="edf_ea1"
replace plotorder = 7 if varname=="macrofci1"

keep if plotorder<.

tempfile risk
save `risk'

****************************************************
* FIGURE 3: FUNDING TRANSMISSION
****************************************************

use `funding', clear

foreach shock in cmp ofg lsap dfg {
    replace b_`shock'  = 10*b_`shock'  if varname=="lusdeur1"
    replace se_`shock' = 10*se_`shock' if varname=="lusdeur1"
}

gen lo_cmp  = b_cmp  - 1.96*se_cmp
gen hi_cmp  = b_cmp  + 1.96*se_cmp

gen lo_ofg  = b_ofg  - 1.96*se_ofg
gen hi_ofg  = b_ofg  + 1.96*se_ofg

gen lo_lsap = b_lsap - 1.96*se_lsap
gen hi_lsap = b_lsap + 1.96*se_lsap

gen lo_dfg  = b_dfg  - 1.96*se_dfg
gen hi_dfg  = b_dfg  + 1.96*se_dfg

label define fundinglbl ///
1  "US 2y" ///
2  "US 5y" ///
3  "US 10y" ///
5  "FX (x10)" ///
7  "EA 2y" ///
8  "EA 5y" ///
9  "EA 10y" ///
11 "EA bank bonds" ///
12 "Senior" ///
13 "Junior" ///
15 "DE bonds" ///
16 "FR bonds" ///
17 "IT bonds" ///
18 "ES bonds", replace

label values plotorder fundinglbl
sort plotorder

twoway ///
(rcap hi_cmp lo_cmp plotorder, horizontal ///
      lcolor(navy%60) lwidth(thin)) ///
(scatter plotorder b_cmp, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(navy)), ///
yscale(reverse) ///
xscale(range(-6 3)) ///
xlabel(-6(2)2, labsize(small) nogrid) ///
ylabel(1 2 3 5 7 8 9 11 12 13 15 16 17 18, valuelabel angle(0) labsize(vsmall) nogrid) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
yline(4.5 7.5 10.5, lcolor(gs13) lpattern(dash)) ///
legend(off) ///
graphregion(color(white)) ///
plotregion(color(white)) ///
title("CMP", size(medlarge)) ///
xtitle("Response", size(vsmall)) ///
ytitle("")

graph save ///
"$root/CMP_funding.gph", replace

twoway ///
(rcap hi_ofg lo_ofg plotorder, horizontal ///
      lcolor(forest_green%60) lwidth(thin)) ///
(scatter plotorder b_ofg, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(forest_green)), ///
yscale(reverse) ///
xscale(range(-6 3)) ///
xlabel(-6(2)2, labsize(small) nogrid) ///
ylabel(1 2 3 5 7 8 9 11 12 13 15 16 17 18, valuelabel angle(0) labsize(vsmall) nogrid) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
yline(4.5 7.5 10.5, lcolor(gs13) lpattern(dash)) ///
legend(off) ///
graphregion(color(white)) ///
plotregion(color(white)) ///
title("OFG", size(medlarge)) ///
xtitle("Response", size(vsmall)) ///
ytitle(" ")

graph save ///
"$root/OFG_funding.gph", replace

twoway ///
(rcap hi_lsap lo_lsap plotorder, horizontal ///
      lcolor(maroon%60) lwidth(thin)) ///
(scatter plotorder b_lsap, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(maroon)), ///
yscale(reverse) ///
xscale(range(-6 3)) ///
xlabel(-6(2)2, labsize(small) nogrid) ///
ylabel(1 2 3 5 7 8 9 11 12 13 15 16 17 18, valuelabel angle(0) labsize(vsmall) nogrid) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
yline(4.5 7.5 10.5, lcolor(gs13) lpattern(dash)) ///
legend(off) ///
graphregion(color(white)) ///
plotregion(color(white)) ///
title("LSAP", size(medlarge)) ///
xtitle("Response", size(vsmall)) ///
ytitle(" ")

graph save ///
"$root/LSAP_funding.gph", replace

twoway ///
(rcap hi_dfg lo_dfg plotorder, horizontal ///
      lcolor(orange%60) lwidth(thin)) ///
(scatter plotorder b_dfg, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(dkorange)), ///
yscale(reverse) ///
xscale(range(-6 3)) ///
xlabel(-6(2)2, labsize(small) nogrid) ///
ylabel(1 2 3 5 7 8 9 11 12 13 15 16 17 18, valuelabel angle(0) labsize(vsmall) nogrid) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
yline(4.5 7.5 10.5, lcolor(gs13) lpattern(dash)) ///
legend(off) ///
graphregion(color(white)) ///
plotregion(color(white)) ///
title("DFG", size(medlarge)) ///
xtitle("Response", size(vsmall)) ///
ytitle(" ")

graph save ///
"$root/DFG_funding.gph", replace

graph combine ///
"$root/CMP_funding.gph" ///
"$root/OFG_funding.gph" ///
"$root/LSAP_funding.gph" ///
"$root/DFG_funding.gph", ///
cols(2) name(Figure3, replace)

graph save "$root/Figure3.gph", replace
graph export "$root/Figure3.png", replace ///
    width(5000) height(5000)


****************************************************
* FIGURE 4: EQUITY AND RISK
****************************************************

use `risk', clear

foreach shock in cmp ofg lsap dfg {

    replace b_`shock'  = 100*b_`shock' ///
        if varname=="edf_ea1"
    replace se_`shock' = 100*se_`shock' ///
        if varname=="edf_ea1"

	replace b_`shock'  = 100*b_`shock' ///
        if varname=="macrofci1"
    replace se_`shock' = 100*se_`shock' ///
        if varname=="macrofci1"
}

gen lo_cmp  = b_cmp  - 1.96*se_cmp
gen hi_cmp  = b_cmp  + 1.96*se_cmp

gen lo_ofg  = b_ofg  - 1.96*se_ofg
gen hi_ofg  = b_ofg  + 1.96*se_ofg

gen lo_lsap = b_lsap - 1.96*se_lsap
gen hi_lsap = b_lsap + 1.96*se_lsap

gen lo_dfg  = b_dfg  - 1.96*se_dfg
gen hi_dfg  = b_dfg  + 1.96*se_dfg

label define risklbl ///
1 "EA equity" ///
2 "DE equity" ///
3 "FR equity" ///
4 "IT equity" ///
5 "ES equity" ///
6 "Credit risk" ///
7 "FCI", replace

label values plotorder risklbl
sort plotorder

twoway ///
(rcap hi_cmp lo_cmp plotorder, horizontal ///
      lcolor(navy%60) lwidth(thin)) ///
(scatter plotorder b_cmp, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(navy)), ///
yline(5.5,lcolor(gs10)) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
ylabel(1(1)7,valuelabel angle(0) labsize(medsmall) nogrid) ///
xscale(range(-4 4)) xlabel(-4(2)4, labsize(small) nogrid) ///
yscale(reverse) ///
legend(off) ///
title("CMP") ///
xtitle("Response") ///
ytitle("")

graph save "$root/CMP_risk.gph", replace

twoway ///
(rcap hi_ofg lo_ofg plotorder, horizontal ///
      lcolor(forest_green%60) lwidth(thin)) ///
(scatter plotorder b_ofg, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(forest_green)), ///
yline(5.5,lcolor(gs10)) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
ylabel(1(1)7,valuelabel angle(0) labsize(medsmall) nogrid) ///
xscale(range(-4 4)) xlabel(-4(2)4, labsize(small) nogrid) ///
yscale(reverse) ///
legend(off) ///
title("OFG") ///
xtitle("Response") ///
ytitle("")

graph save "$root/OFG_risk.gph", replace

twoway ///
(rcap hi_lsap lo_lsap plotorder, horizontal ///
      lcolor(maroon%60) lwidth(thin)) ///
(scatter plotorder b_lsap, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(maroon)), ///
yline(5.5,lcolor(gs10)) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
ylabel(1(1)7,valuelabel angle(0) labsize(medsmall) nogrid) ///
xscale(range(-4 4)) xlabel(-4(2)4, labsize(small) nogrid) ///
yscale(reverse) ///
legend(off) ///
title("LSAP") ///
xtitle("Response") ///
ytitle("")

graph save "$root/LSAP_risk.gph", replace

twoway ///
(rcap hi_dfg lo_dfg plotorder, horizontal ///
      lcolor(orange%60) lwidth(thin)) ///
(scatter plotorder b_dfg, ///
      msymbol(circle) ///
      msize(large) ///
      mcolor(dkorange)), ///
yline(5.5, lcolor(gs10)) ///
xline(0, lcolor(gs8) lpattern(shortdash)) ///
ylabel(1(1)7, valuelabel angle(0) labsize(medsmall) nogrid) ///
xscale(range(-4 4)) xlabel(-4(2)4, labsize(small) nogrid) ///
yscale(reverse) ///
legend(off) ///
title("DFG") ///
xtitle("Response") ///
ytitle("")

graph save ///
"$root/DFG_risk.gph", replace


graph combine ///
"$root/CMP_risk.gph" ///
"$root/OFG_risk.gph" ///
"$root/LSAP_risk.gph" ///
"$root/DFG_risk.gph", ///
cols(2) name(Figure4, replace)

graph save "$root/Figure4.gph", replace
graph export "$root/Figure4.png", replace ///
    width(5000) height(5000)

* Restore full dataset for table creation
use `chartdata', clear
gen sortorder = .

replace sortorder = 1  if varname=="fed2yr0"
replace sortorder = 2  if varname=="fed5yr0"
replace sortorder = 3  if varname=="fed10yr0"

replace sortorder = 4  if varname=="lusdeur0"
replace sortorder = 5  if varname=="lusdeur1"

replace sortorder = 6  if varname=="ea2yr0"
replace sortorder = 7  if varname=="ea2yr1"

replace sortorder = 8  if varname=="ea5yr0"
replace sortorder = 9  if varname=="ea5yr1"

replace sortorder = 10 if varname=="ea10yr0"
replace sortorder = 11 if varname=="ea10yr1"

replace sortorder = 12 if varname=="bankbondyields0"
replace sortorder = 13 if varname=="bankbondyields1"

replace sortorder = 14 if varname=="bankbondyields_sen0"
replace sortorder = 15 if varname=="bankbondyields_sen1"

replace sortorder = 16 if varname=="bankbondyields_sub0"
replace sortorder = 17 if varname=="bankbondyields_sub1"

replace sortorder = 18 if varname=="bankstocks0"
replace sortorder = 19 if varname=="bankstocks1"

replace sortorder = 20 if varname=="edf_ea1"
replace sortorder = 22 if varname=="macrofci1"

sort sortorder
* t-stats
gen t_cmp  = b_cmp  / se_cmp
gen t_ofg  = b_ofg  / se_ofg
gen t_lsap = b_lsap / se_lsap
gen t_dfg  = b_dfg  / se_dfg

* stars
foreach v in cmp ofg lsap dfg {
    gen star_`v' = cond(abs(t_`v')>2.58,"***", ///
                   cond(abs(t_`v')>1.96,"**", ///
                   cond(abs(t_`v')>1.65,"*","")))
}

* coefficients
gen cmp_b  = string(b_cmp,"%9.2f")  + star_cmp
gen ofg_b  = string(b_ofg,"%9.2f")  + star_ofg
gen lsap_b = string(b_lsap,"%9.2f") + star_lsap
gen dfg_b  = string(b_dfg,"%9.2f")  + star_dfg

* SEs
gen cmp_se  = "(" + string(se_cmp,"%9.2f")  + ")"
gen ofg_se  = "(" + string(se_ofg,"%9.2f")  + ")"
gen lsap_se = "(" + string(se_lsap,"%9.2f") + ")"
gen dfg_se  = "(" + string(se_dfg,"%9.2f")  + ")"

tempfile formatted
save `formatted'

****************************************************
* 9. STACK COEFFICIENTS AND SEs
****************************************************

tempfile coef se

* --- reload formatted dataset ---
use `formatted', clear

* --- coefficients ---
capture drop id
gen id = _n
keep id varname cmp_b ofg_b lsap_b dfg_b
rename (cmp_b ofg_b lsap_b dfg_b) (cmp ofg lsap dfg)
gen order = 1
save `coef'

* --- reload again for SEs ---
use `formatted', clear

capture drop id
gen id = _n
keep id varname cmp_se ofg_se lsap_se dfg_se
rename (cmp_se ofg_se lsap_se dfg_se) (cmp ofg lsap dfg)
replace varname = " "
gen order = 2
save `se'

* --- combine ---
use `coef', clear
append using `se'

sort id order
drop id order


****************************************************
* 10. LABEL VARIABLES
****************************************************
replace varname = "US 2y (h=0)" if varname=="fed2yr0"
replace varname = "US 5y (h=0)" if varname=="fed5yr0"
replace varname = "US 10y (h=0)" if varname=="fed10yr0"
replace varname = "EA 2y (h=0)" if varname=="ea2yr0"
replace varname = "EA 2y (h=1)" if varname=="ea2yr1"
replace varname = "EA 5y (h=0)" if varname=="ea5yr0"
replace varname = "EA 5y (h=1)" if varname=="ea5yr1"
replace varname = "FX (USD/EUR) (h=0)" if varname=="lusdeur0"
replace varname = "FX (USD/EUR) (h=1)" if varname=="lusdeur1"
replace varname = "EA bank bonds (h=0)" if varname=="bankbondyields0"
replace varname = "EA bank bonds (h=1)" if varname=="bankbondyields1"
replace varname = "EA bank equity (h=0)" if varname=="bankstocks0"
replace varname = "EA bank equity (h=1)" if varname=="bankstocks1"
replace varname = "Credit risk (h=1)" if varname=="edf_ea1"
replace varname = "Macro FCI (h=1)" if varname=="macrofci1"
replace varname = "EA 10y (h=0)" if varname=="ea10yr0"
replace varname = "EA 10y (h=1)" if varname=="ea10yr1"
replace varname = "EA bank bonds (senior, h=0)" if varname=="bankbondyields_sen0"
replace varname = "EA bank bonds (senior, h=1)" if varname=="bankbondyields_sen1"
replace varname = "EA bank bonds (subordinated, h=0)" if varname=="bankbondyields_sub0"
replace varname = "EA bank bonds (subordinated, h=1)" if varname=="bankbondyields_sub1"


****************************************************
* 11. ADD SUMMARY ROWS
****************************************************

tempfile main_table
save `main_table'

clear
set obs 2

gen str20 varname = ""
replace varname = "Observations"  in 1
replace varname = "FOMC meetings" in 2

gen str12 cmp  = ""
gen str12 ofg  = ""
gen str12 lsap = ""
gen str12 dfg  = ""

replace cmp  = string(scalar(N_total), "%9.0f") in 1
replace ofg  = string(scalar(N_total), "%9.0f") in 1
replace lsap = string(scalar(N_total), "%9.0f") in 1
replace dfg  = string(scalar(N_total), "%9.0f") in 1

replace cmp  = string(scalar(N_FOMC), "%9.0f") in 2
replace ofg  = string(scalar(N_FOMC), "%9.0f") in 2
replace lsap = string(scalar(N_FOMC), "%9.0f") in 2
replace dfg  = string(scalar(N_FOMC), "%9.0f") in 2

tempfile summary
save `summary'

use `main_table', clear
append using `summary'



****************************************************
* 12. FINAL EXPORT (CLEAN VERSION)
****************************************************

capture label variable varname "Variable"

label variable cmp  "Conventional Monetary Policy"
label variable ofg  "Odyssean Forward Guidance"
label variable lsap "Quantitative Easing"
label variable dfg  "Delphic Forward Guidance"

export excel varname cmp ofg lsap dfg ///
using "$root/HFI_Table_Figure3and4_HAC.xlsx", ///
replace firstrow(varlabels)