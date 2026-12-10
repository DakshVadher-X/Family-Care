package Healthcare.HC.Controller;

import Healthcare.HC.Entity.FamilyMember;
import Healthcare.HC.Security.AppUserDetails;
import Healthcare.HC.Security.ClientIp;
import Healthcare.HC.Service.AccessScopeService;
import Healthcare.HC.Service.AppointmentService;
import Healthcare.HC.dto.AppointmentForm;
import Healthcare.HC.dto.AppointmentView;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.data.domain.Page;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.List;

@Controller
@RequestMapping("/app/appointments")
public class AppointmentController {

    private static final String BINDING_KEY = "org.springframework.validation.BindingResult.appointmentForm";
    private static final DateTimeFormatter LOCAL_DT_INPUT_FMT = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm");

    private final AccessScopeService accessScopeService;
    private final AppointmentService appointmentService;

    public AppointmentController(AccessScopeService accessScopeService, AppointmentService appointmentService) {
        this.accessScopeService = accessScopeService;
        this.appointmentService = appointmentService;
    }

    @GetMapping
    public String listAppointments(@AuthenticationPrincipal AppUserDetails userDetails,
                                   @RequestParam(name = "memberId", required = false) Long memberId,
                                   @RequestParam(name = "tab", required = false) String tab,
                                   @RequestParam(name = "page", defaultValue = "0") int page,
                                   @RequestParam(name = "new", required = false) String openNew,
                                   Model model) {
        Long userId = accessScopeService.requireUserId(userDetails);
        String normalizedTab = appointmentService.normalizeTab(tab);

        List<FamilyMember> ownedMembers = accessScopeService.getOwnedMembers(userId);
        Page<AppointmentView> appointmentsPage = appointmentService.listAppointments(userId, memberId, normalizedTab, page);
        int currentPage = appointmentsPage.getTotalPages() == 0 ? 0 : appointmentsPage.getNumber();

        model.addAttribute("members", ownedMembers);
        model.addAttribute("selectedMemberId", memberId);
        model.addAttribute("currentTab", normalizedTab);
        model.addAttribute("appointmentsPage", appointmentsPage);
        model.addAttribute("currentPage", currentPage);
        model.addAttribute("totalPages", appointmentsPage.getTotalPages());
        model.addAttribute("statuses", AppointmentService.ALLOWED_STATUSES);
        model.addAttribute("defaultDateTimeIso",
                LocalDateTime.now().plusDays(1).withHour(10).withMinute(0).truncatedTo(ChronoUnit.MINUTES).format(LOCAL_DT_INPUT_FMT));
        populateUserAttributes(model, userDetails);

        if (!model.containsAttribute("appointmentForm")) {
            AppointmentForm form = new AppointmentForm();
            if (memberId != null) {
                form.setFamilyMemberId(memberId);
            }
            form.setDateTime(LocalDateTime.now().plusDays(1).withHour(10).withMinute(0).truncatedTo(ChronoUnit.MINUTES));
            model.addAttribute("appointmentForm", form);
        }
        if ("1".equals(openNew) && !model.containsAttribute("openAppointmentModal")) {
            model.addAttribute("openAppointmentModal", true);
        }

        return "app/appointments";
    }

    @PostMapping
    public String createAppointment(@AuthenticationPrincipal AppUserDetails userDetails,
                                    @Valid @ModelAttribute("appointmentForm") AppointmentForm form,
                                    BindingResult bindingResult,
                                    @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                    @RequestParam(name = "filterTab", required = false) String filterTab,
                                    HttpServletRequest request,
                                    RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        appointmentService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("appointmentForm", form);
            redirectAttributes.addFlashAttribute("openAppointmentModal", true);
            return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
        }

        try {
            AppointmentService.SaveResult result = appointmentService.createAppointment(userDetails, form, ClientIp.of(request));
            redirectAttributes.addFlashAttribute("successMessage", "Appointment booked successfully.");
            if (result.timeConflictWarning()) {
                redirectAttributes.addFlashAttribute("warningMessage",
                        "Heads up: this member already has another appointment scheduled at that time.");
            }
            String redirectTab = redirectTabForStatus(form.getStatus(), filterTab);
            return buildFilterRedirect(filterMemberId, redirectTab, redirectAttributes);
        } catch (IllegalArgumentException ex) {
            redirectAttributes.addFlashAttribute("errorMessage", ex.getMessage());
            return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
        }
    }

    @PostMapping("/{id}")
    public String updateAppointment(@PathVariable("id") Long id,
                                    @AuthenticationPrincipal AppUserDetails userDetails,
                                    @Valid @ModelAttribute("appointmentForm") AppointmentForm form,
                                    BindingResult bindingResult,
                                    @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                    @RequestParam(name = "filterTab", required = false) String filterTab,
                                    HttpServletRequest request,
                                    RedirectAttributes redirectAttributes) {
        Long userId = accessScopeService.requireUserId(userDetails);
        accessScopeService.requireOwnedAppointment(id, userId);
        if (form.getFamilyMemberId() != null) {
            accessScopeService.requireOwnedMember(form.getFamilyMemberId(), userId);
        }

        appointmentService.validateAndNormalizeForm(form, bindingResult);
        if (bindingResult.hasErrors()) {
            redirectAttributes.addFlashAttribute(BINDING_KEY, bindingResult);
            redirectAttributes.addFlashAttribute("appointmentForm", form);
            redirectAttributes.addFlashAttribute("openAppointmentModal", true);
            redirectAttributes.addFlashAttribute("editingAppointmentId", id);
            return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
        }

        AppointmentService.SaveResult result = appointmentService.updateAppointment(userDetails, id, form, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Appointment updated successfully.");
        if (result.timeConflictWarning()) {
            redirectAttributes.addFlashAttribute("warningMessage",
                    "Heads up: this member already has another appointment scheduled at that time.");
        }
        return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
    }

    @PostMapping("/{id}/cancel")
    public String cancelAppointment(@PathVariable("id") Long id,
                                    @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                    @RequestParam(name = "filterTab", required = false) String filterTab,
                                    @AuthenticationPrincipal AppUserDetails userDetails,
                                    HttpServletRequest request,
                                    RedirectAttributes redirectAttributes) {
        appointmentService.changeStatus(userDetails, id, "CANCELLED", ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Appointment cancelled.");
        return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
    }

    @PostMapping("/{id}/complete")
    public String completeAppointment(@PathVariable("id") Long id,
                                      @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                      @RequestParam(name = "filterTab", required = false) String filterTab,
                                      @AuthenticationPrincipal AppUserDetails userDetails,
                                      HttpServletRequest request,
                                      RedirectAttributes redirectAttributes) {
        appointmentService.changeStatus(userDetails, id, "COMPLETED", ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Appointment marked as completed.");
        return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
    }

    @PostMapping("/{id}/delete")
    public String deleteAppointment(@PathVariable("id") Long id,
                                    @RequestParam(name = "filterMemberId", required = false) Long filterMemberId,
                                    @RequestParam(name = "filterTab", required = false) String filterTab,
                                    @AuthenticationPrincipal AppUserDetails userDetails,
                                    HttpServletRequest request,
                                    RedirectAttributes redirectAttributes) {
        appointmentService.deleteAppointment(userDetails, id, ClientIp.of(request));
        redirectAttributes.addFlashAttribute("successMessage", "Appointment deleted.");
        return buildFilterRedirect(filterMemberId, filterTab, redirectAttributes);
    }

    private String redirectTabForStatus(String status, String currentFilterTab) {
        if ("CANCELLED".equals(status)) return "cancelled";
        if ("COMPLETED".equals(status)) return "past";
        return appointmentService.normalizeTab(currentFilterTab);
    }

    private String buildFilterRedirect(Long filterMemberId, String filterTab, RedirectAttributes redirectAttributes) {
        if (filterMemberId != null) {
            redirectAttributes.addAttribute("memberId", filterMemberId);
        }
        String tab = appointmentService.normalizeTab(filterTab);
        if (!"upcoming".equals(tab)) {
            redirectAttributes.addAttribute("tab", tab);
        }
        return "redirect:/app/appointments";
    }

    private void populateUserAttributes(Model model, AppUserDetails userDetails) {
        String fullName = userDetails != null ? userDetails.getFullName() : "Family User";
        String email = userDetails != null ? userDetails.getEmail() : "";
        model.addAttribute("userFullName", fullName);
        model.addAttribute("userEmail", email);
        model.addAttribute("userInitials", extractInitials(fullName));
    }

    private String extractInitials(String fullName) {
        if (fullName == null || fullName.isBlank()) return "FC";
        String[] parts = fullName.trim().split("\\s+");
        if (parts.length == 1) {
            return parts[0].substring(0, Math.min(2, parts[0].length())).toUpperCase();
        }
        return (parts[0].substring(0, 1) + parts[parts.length - 1].substring(0, 1)).toUpperCase();
    }
}
